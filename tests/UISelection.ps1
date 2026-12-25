# Which sessions of Test-RepereUI.ps1 a change to that file itself goes through, for Test-Changed.ps1 (dot-sourced): the
# functions and the sessions that changed, then the sessions that call those functions, directly or through others. When
# it can't tell, every session: a run too long costs minutes, a session wrongly left out breaks master.
# tests\Unit\TestMap.Tests.ps1 checks what it picks.

function Get-UICodeSignature([string]$Code) {
    # Its code without the comments and the blank lines: two versions with the same one run the same.
    $tokens = $errors = $null
    $null = [System.Management.Automation.Language.Parser]::ParseInput($Code, [ref]$tokens, [ref]$errors)
    $signature = [System.Text.StringBuilder]::new()
    $end = 0
    $newLine = $true
    foreach ($token in $tokens) {
        if ($token.Kind -eq 'Comment' -and $token.Text -notmatch '^#requires') { continue }
        if ($token.Kind -in 'NewLine', 'EndOfInput') {
            if (-not $newLine) { $null = $signature.Append("`n") }
            $newLine = $true
            continue
        }
        # A space counts (« f .x » isn't « f.x »), how many don't.
        if (-not $newLine -and $token.Extent.StartOffset -gt $end) { $null = $signature.Append(' ') }
        $null = $signature.Append($token.Text)
        $end = $token.Extent.EndOffset
        $newLine = $false
    }
    $signature.ToString().TrimEnd()
}

function Get-UITestPart([string]$Code) {
    # The file's parts: its functions, its sessions ($sessionRun['<name>'] = { … }, in the main try) and the rest (Rest),
    # each with its text and the names it holds, which are the functions it may call. Nothing when it doesn't parse.
    $Code = $Code.TrimStart([char]0xFEFF) -replace "`r`n", "`n"
    $tokens = $errors = $null
    $ast = [System.Management.Automation.Language.Parser]::ParseInput($Code, [ref]$tokens, [ref]$errors)
    if ($errors) { return }

    $isSession = {
        param($statement)
        $statement -is [System.Management.Automation.Language.AssignmentStatementAst] -and
        $statement.Left -is [System.Management.Automation.Language.IndexExpressionAst] -and
        $statement.Left.Target.Extent.Text -eq '$sessionRun' -and
        $statement.Left.Index -is [System.Management.Automation.Language.StringConstantExpressionAst]
    }
    # Every name in the code, not only the commands': a function can be called by its name in a string (& $name).
    $getName = {
        param($node)
        foreach ($found in $node.FindAll({
                    param($inner)
                    $inner -is [System.Management.Automation.Language.StringConstantExpressionAst] -or
                    ($inner -is [System.Management.Automation.Language.VariableExpressionAst] -and $inner.VariablePath.DriveName -eq 'function')
                }, $true)) {
            if ($found -is [System.Management.Automation.Language.StringConstantExpressionAst]) { $found.Value } else { $found.VariablePath.UserPath -replace '^function:' }
        }
    }

    $functions = @{}
    $sessions = @{}
    $cuts = [System.Collections.Generic.List[object]]::new()
    $statements = @($ast.EndBlock.Statements | ForEach-Object {
            $_
            if ($_ -is [System.Management.Automation.Language.TryStatementAst]) { $_.Body.Statements }
        })
    foreach ($statement in $statements) {
        if ($statement -is [System.Management.Automation.Language.FunctionDefinitionAst]) { $table, $name = $functions, $statement.Name }
        elseif (& $isSession $statement) { $table, $name = $sessions, $statement.Left.Index.Value }
        else { continue }
        # Defined twice: both count.
        if (-not $table.ContainsKey($name)) { $table[$name] = @{ Text = ''; Names = @() } }
        $table[$name].Text += $statement.Extent.Text + "`n"
        $table[$name].Names += @(& $getName $statement)
        $cuts.Add($statement.Extent)
    }

    $rest = [System.Text.StringBuilder]::new($Code)
    foreach ($cut in $cuts | Sort-Object StartOffset -Descending) { $null = $rest.Remove($cut.StartOffset, $cut.EndOffset - $cut.StartOffset) }
    $restAst = [System.Management.Automation.Language.Parser]::ParseInput($rest.ToString(), [ref]$tokens, [ref]$errors)
    if ($errors) { return }
    @{ Functions = $functions; Sessions = $sessions; Rest = @{ Text = $rest.ToString(); Names = @(& $getName $restAst) } }
}

function Select-UISession([string]$Before, [string]$After) {
    # Sessions: those to run for the change from one version of Test-RepereUI.ps1 to the other, '*' for every one, none
    # when only comments changed. Why: a line for each thing that changed.
    $everyOne = { param($why) @{ Sessions = @('*'); Why = @("every session: $why") } }
    $old = Get-UITestPart $Before
    $new = Get-UITestPart $After
    if (-not $old -or -not $new) { return & $everyOne "Test-RepereUI.ps1 doesn't parse" }
    if (-not $new.Sessions.Count) { return & $everyOne 'no session found in Test-RepereUI.ps1' }

    $isChanged = {
        param($one, $other)
        if (-not $one -or -not $other) { return $true }
        $one.Text -cne $other.Text -and (Get-UICodeSignature $one.Text) -cne (Get-UICodeSignature $other.Text)
    }
    if (& $isChanged $old.Rest $new.Rest) { return & $everyOne 'code outside its functions and sessions changed' }

    $picked = [System.Collections.Generic.SortedSet[string]]::new([System.StringComparer]::OrdinalIgnoreCase)
    $why = [System.Collections.Generic.List[string]]::new()
    foreach ($name in @($old.Sessions.Keys) + @($new.Sessions.Keys) | Sort-Object -Unique) {
        if (-not (& $isChanged $old.Sessions[$name] $new.Sessions[$name])) { continue }
        # A session removed has nothing to run.
        if ($new.Sessions.ContainsKey($name)) { $null = $picked.Add($name) }
        $why.Add("session $name changed")
    }

    foreach ($name in @($old.Functions.Keys) + @($new.Functions.Keys) | Sort-Object -Unique) {
        if (-not (& $isChanged $old.Functions[$name] $new.Functions[$name])) { continue }
        # What calls it, in either version: a call removed changes its session too.
        $reached = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::OrdinalIgnoreCase)
        $null = $reached.Add($name)
        do {
            $count = $reached.Count
            foreach ($version in $old, $new) {
                foreach ($caller in $version.Functions.Keys) {
                    if (-not $reached.Contains($caller) -and $reached.Overlaps([string[]]$version.Functions[$caller].Names)) { $null = $reached.Add($caller) }
                }
            }
        } while ($reached.Count -gt $count)
        foreach ($version in $old, $new) {
            if ($reached.Overlaps([string[]]$version.Rest.Names)) { return & $everyOne "$name changed, which every run goes through" }
        }
        $through = @(foreach ($version in $old, $new) {
                foreach ($session in $version.Sessions.Keys) { if ($reached.Overlaps([string[]]$version.Sessions[$session].Names)) { $session } }
            }) | Sort-Object -Unique
        if (-not $through) { return & $everyOne "$name changed, and no session was found to call it" }
        $through = @($through | Where-Object { $new.Sessions.ContainsKey($_) })
        foreach ($session in $through) { $null = $picked.Add($session) }
        $why.Add("$name changed: $(if ($through.Count -eq $new.Sessions.Count) { 'every session' } else { $through -join ', ' })")
    }
    if (-not $why.Count) { $why.Add('only comments changed: no session') }
    @{ Sessions = @($picked); Why = @($why) }
}
