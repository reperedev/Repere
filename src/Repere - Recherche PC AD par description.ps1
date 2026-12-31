# PositionalBinding off, and what PowerShell would refuse itself (an unknown option or language, a value too many) is
# taken in and refused below in a dialog: Repère.cmd hides the console, so PowerShell's own refusal would show nowhere.
[CmdletBinding(PositionalBinding = $false)]
param(
    # Use the fake AD (FakeAD\FakeAD.psm1) even on a computer joined to a domain.
    [switch]$FakeAD,

    # With the fake AD, adds this many computers to demo.local, to try large results.
    [int]$ExtraFakeComputers = 0,

    # The domains to offer, in this order, separated by commas without spaces. Empty = every domain of the user's
    # forest.
    [string[]]$Domains = @(),

    # Where « Déplacer vers… » can move computers: these OUs and those under them, separated by semicolons (a DN has
    # commas). Empty = every OU (except Domain Controllers) and the default computers container.
    [string[]]$MoveRoots = @(),

    # fr or en, instead of the language chosen in Paramètres. Checked below, not by a ValidateSet.
    [string]$Language = '',

    # Don't ask GitHub whether a newer Repère is out.
    [switch]$NoUpdateCheck,

    # Everything else on the command line, refused below by name.
    [Parameter(ValueFromRemainingArguments, DontShow)]
    [string[]]$UnknownArguments = @()
)

# tools\New-RepereRelease.ps1 names the release after it.
$script:RepereVersion = '0.17.0'

# For the UI tests' -Strict. Read directly, not through Get-TestHook, so it works on a real domain too: it changes no
# result and no file.
if ($env:REPERE_STRICT) {
    Set-StrictMode -Version Latest
    # Room for every error of a session in $Error, written as they come (Write-StrictError).
    Set-Variable -Name MaximumErrorCount -Value 32768 -Scope Global
}

# What stops Repère before its window opens: said in the console and in a dialog, since the console is hidden or closes
# at once. No dialog where nobody could close it (a service, pwsh -NonInteractive). Written for any PowerShell, since it
# also tells an older one to upgrade. Defined before any other file loads, for the trap below.
function Exit-Repere([string]$Message) {
    $Host.UI.WriteErrorLine($Message)
    if (Get-Command Close-RepereSplash -ErrorAction Ignore) { Close-RepereSplash }
    if ([Environment]::UserInteractive -and -not ([Environment]::GetCommandLineArgs() -match '^-noni')) {
        Add-Type -AssemblyName PresentationFramework
        $title = if (Get-Command Tr -ErrorAction Ignore) { Tr 'Repère' } else { 'Repère' }
        $null = [System.Windows.MessageBox]::Show($Message, $title, 'OK', 'Error')
    }
    exit 1
}

# An error before the window shows stops Repère and says why, rather than leaving a window half made or nothing at all.
# A trap covers the whole script wherever it's written; once the window shows, it does nothing. With a PowerShell older
# than 7.6, the version check below says what to do.
$script:RepereStarting = $true
trap {
    if ($script:RepereStarting -and $PSVersionTable.PSVersion -ge [version]'7.6') {
        # A parse error's message already says where.
        $reason = $_.Exception.Message
        if ($_.Exception -isnot [System.Management.Automation.ParseException] -and $_.InvocationInfo) { $reason += "`n$($_.InvocationInfo.PositionMessage)" }
        $text = if (Get-Command Tr -ErrorAction Ignore) { Tr "Repère n'a pas pu démarrer : {0}" } else { "Repère n'a pas pu démarrer : {0}" }
        Exit-Repere ($text -f $reason)
    }
}

# First, so that the text of the other files, and the reasons to stop below, are in the right language.
. "$PSScriptRoot\Settings.ps1"
. "$PSScriptRoot\Language.ps1"
Initialize-Language $(if ($Language -in 'fr', 'en') { $Language } else { '' })

# WPF's Fluent theme came with PowerShell 7.5 (.NET 9), whose support ended on 2026-11-10.
if ($PSVersionTable.PSVersion -lt [version]'7.6') {
    Exit-Repere ((Tr 'Repère demande PowerShell 7.6 ou plus récent (installé : {0}). Installez-le avec winget install --id Microsoft.PowerShell --source winget, puis relancez Repère : pwsh -File "{1}"') -f $PSVersionTable.PSVersion, $PSCommandPath)
}

if ($Language -and $Language -notin 'fr', 'en') {
    Exit-Repere ((Tr 'Langue inconnue pour -Language : « {0} ». Repère est en français (-Language fr) ou en anglais (-Language en).') -f $Language)
}
if ($UnknownArguments.Count) {
    Exit-Repere ((Tr 'Option de lancement inconnue : {0}. Les options sont -Domains, -MoveRoots, -Language et -NoUpdateCheck ; une liste s''écrit sans espace après les virgules, comme -Domains a.local,b.local. Vérifiez la cible du raccourci.') -f ($UnknownArguments -join ' '))
}

Add-Type -AssemblyName PresentationFramework
if ([System.Threading.Thread]::CurrentThread.GetApartmentState() -ne 'STA') {
    Exit-Repere ((Tr 'La fenêtre de Repère demande un thread STA : relancez Repère sans -MTA (pwsh -File "{0}").') -f $PSCommandPath)
}
# Repère's own button in the taskbar, not PowerShell's: set before any window opens.
. "$PSScriptRoot\Taskbar.ps1"
Set-RepereAppId
# On a thread of its own while the rest loads; closed once the window has drawn.
. "$PSScriptRoot\Splash.ps1"
Show-RepereSplash "$PSScriptRoot\compass.png"

# GetCurrentForest asks a domain controller, and off the network it can take long to answer, or never: it's asked on a
# thread of its own from here on, while the rest loads. Repère starts on the list the forest last gave (domaines.json),
# and the answer updates it once the window shows (Watch-DomainLookup).

# Run on the lookup's runspace, which has no commands, only .NET and the language. -Fake returns the domains given,
# after -Delay milliseconds, or fails with -Failure (the UI tests').
$script:DomainLookupScript = {
    param([bool]$Fake, [string[]]$Domains, [int]$Delay, [string]$Failure)
    $ErrorActionPreference = 'Stop'
    if ($Fake) {
        if ($Delay -gt 0) { [System.Threading.Thread]::Sleep($Delay) }
        if ($Failure) { throw $Failure }
        return $Domains
    }
    $forest = [System.DirectoryServices.ActiveDirectory.Forest]::GetCurrentForest()
    try { foreach ($domain in $forest.Domains) { [string]$domain.Name } }
    finally { $forest.Dispose() }
}.ToString()

function Start-DomainLookup([switch]$Fake, [string[]]$Domains, [int]$Delay, [string]$Failure) {
    # Returns at once what Receive-DomainLookup reads the answer from. A lookup that can't start already has its answer:
    # why.
    try {
        # Loaded here: that runspace has no Add-Type.
        if (-not $Fake) { Add-Type -AssemblyName System.DirectoryServices }
        $sessionState = [System.Management.Automation.Runspaces.InitialSessionState]::Create()
        # Empty, it would run no script at all (NoLanguage).
        $sessionState.LanguageMode = 'FullLanguage'
        $runspace = [runspacefactory]::CreateRunspace($sessionState)
        $runspace.Open()
        $shell = [powershell]::Create()
        $shell.Runspace = $runspace
        $null = $shell.AddScript($script:DomainLookupScript).AddArgument([bool]$Fake).AddArgument([string[]]@($Domains)).AddArgument($Delay).AddArgument($Failure)
        @{ Shell = $shell; Run = $shell.BeginInvoke(); Watch = [System.Diagnostics.Stopwatch]::StartNew() }
    }
    catch { @{ Answer = @{ Error = "$($_.Exception.Message)" }; Watch = [System.Diagnostics.Stopwatch]::StartNew() } }
}

function Receive-DomainLookup($Lookup, [int]$Wait = 0) {
    # The lookup's answer, waited for up to -Wait milliseconds: Domains (in the forest's order), or Error. $null while
    # it hasn't answered. The answer is kept, so it can be read again.
    if (-not $Lookup) { return }
    if ($Lookup.Contains('Answer')) { return $Lookup.Answer }
    if (-not $Lookup.Run.AsyncWaitHandle.WaitOne($Wait)) { return }
    $answer = try {
        $names = @($Lookup.Shell.EndInvoke($Lookup.Run) | ForEach-Object { "$_".Trim() } | Where-Object { $_ } | Select-Object -Unique)
        if ($names.Count) { @{ Domains = $names } } else { @{ Error = Tr 'la forêt ne donne aucun domaine' } }
    }
    catch {
        # The first cause, not PowerShell's wrapping of it.
        $cause = $_.Exception
        while ($cause.InnerException) { $cause = $cause.InnerException }
        @{ Error = $cause.Message }
    }
    finally {
        $Lookup.Shell.Runspace.Dispose()
        $Lookup.Shell.Dispose()
    }
    $Lookup.Answer = $answer
    $answer
}

# With pwsh -File, "a.local,b.local" arrives as one string.
$domainList = @($Domains -split ',' | ForEach-Object Trim | Where-Object { $_ })
$script:DomainLookup = if (-not $FakeAD -and -not $domainList.Count) { Start-DomainLookup }

. "$PSScriptRoot\Errors.ps1"
. "$PSScriptRoot\StopShell.ps1"
. "$PSScriptRoot\Theme.ps1"
Initialize-Theme
. "$PSScriptRoot\SpecsWindow.ps1"
. "$PSScriptRoot\RestartDialog.ps1"
. "$PSScriptRoot\GroupsDialog.ps1"
. "$PSScriptRoot\BitLockerDialog.ps1"
. "$PSScriptRoot\LapsDialog.ps1"
. "$PSScriptRoot\ShadowSession.ps1"
. "$PSScriptRoot\RemoteAccess.ps1"
. "$PSScriptRoot\SettingsWindow.ps1"
. "$PSScriptRoot\Changelog.ps1"
. "$PSScriptRoot\Background.ps1"
. "$PSScriptRoot\OuTree.ps1"
. "$PSScriptRoot\Sccm.ps1"
. "$PSScriptRoot\Dhcp.ps1"
. "$PSScriptRoot\ColumnFilter.ps1"
. "$PSScriptRoot\GridText.ps1"
. "$PSScriptRoot\AdvancedSearch.ps1"
# SearchPage.ps1 comes before the pages, which use its helpers.
. "$PSScriptRoot\SearchPage.ps1"
. "$PSScriptRoot\UserPage.ps1"
. "$PSScriptRoot\UserDetails.ps1"
. "$PSScriptRoot\UserRemoval.ps1"
. "$PSScriptRoot\GroupPage.ps1"
. "$PSScriptRoot\DhcpPage.ps1"
# Its answer for one address.
. "$PSScriptRoot\DhcpAnswer.ps1"
# What each address of a scope is, for the map of its addresses.
. "$PSScriptRoot\DhcpMap.ps1"
. "$PSScriptRoot\GroupDetails.ps1"
. "$PSScriptRoot\ComputerDetails.ps1"
. "$PSScriptRoot\GroupCompare.ps1"
. "$PSScriptRoot\SelectionGroups.ps1"
. "$PSScriptRoot\NextName.ps1"
. "$PSScriptRoot\QuickAccess.ps1"

# Off a domain, the fake AD (absent from the release zip). This checks domain membership, not whether a DC answers, so
# an unreachable domain still shows an error. A WMI that doesn't answer is said as such: its $null would read as a
# computer off a domain.
$computerSystem = try { Get-CimInstance -ClassName Win32_ComputerSystem -ErrorAction Stop }
catch {
    if (-not $FakeAD) {
        Exit-Repere ((Tr 'Repère ne peut pas savoir si cet ordinateur est joint à un domaine : WMI ne répond pas (Win32_ComputerSystem : {0}). Redémarrer le service Infrastructure de gestion Windows (Winmgmt), ou l''ordinateur, règle souvent ce problème.') -f $_.Exception.Message)
    }
    $null
}
$useFakeAD = $FakeAD -or -not $computerSystem.PartOfDomain
if ($useFakeAD -and -not (Test-Path -LiteralPath "$PSScriptRoot\FakeAD\FakeAD.psm1")) {
    if ($FakeAD) { Exit-Repere (Tr "AD fictif introuvable : les données d'exemple ne sont que dans le dépôt, pas dans le zip de la release.") }
    Exit-Repere (Tr "Cet ordinateur n'est pas joint à un domaine : Repère a besoin d'Active Directory.")
}
if ($useFakeAD) {
    Write-Host (Tr 'AD fictif utilisé (ordinateur hors domaine ou -FakeAD).')
    if ($ExtraFakeComputers -gt 0) { $env:REPERE_FAKEAD_EXTRA_COMPUTERS = $ExtraFakeComputers }
    Import-Module "$PSScriptRoot\FakeAD\FakeAD.psm1" -ErrorAction Stop
}
else {
    # The ActiveDirectory module takes a second or two to load: it's loaded once the window shows, and each search
    # runspace loads its own copy. Without the AD: drive, which contacts a DC as the module loads.
    $env:ADPS_LoadDefaultDrive = 0
    if (-not (Get-Module -ListAvailable -Name ActiveDirectory)) {
        Exit-Repere (Tr 'Module ActiveDirectory introuvable : installez les outils RSAT pour Active Directory.')
    }
}

# The computer Repère runs on and the account running it: Repère won't disable, delete or move them. With the fake AD,
# none, unless the UI tests name them. A computer's CN isn't always its name (renamed in ADUC, or renamed in the domain
# and not restarted yet), so Computer holds both its current name and the one it takes at its next restart, and
# ComputerDN its DN as of its last policy refresh. All from the registry: AD is asked only when an action needs it
# (Get-SelfComputerDN).
$script:Self = if (-not $useFakeAD) {
    # A value that isn't there (policy never applied) still writes an error with SilentlyContinue: caught instead.
    $pendingName = try { Get-ItemPropertyValue -LiteralPath 'HKLM:\SYSTEM\CurrentControlSet\Control\ComputerName\ComputerName' -Name ComputerName -ErrorAction Stop } catch { $null }
    $policyDN = try { Get-ItemPropertyValue -LiteralPath 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Group Policy\State\Machine' -Name Distinguished-Name -ErrorAction Stop } catch { $null }
    @{ Computer = @([string]$computerSystem.Name, [string]$pendingName | Where-Object { $_ } | Sort-Object -Unique); ComputerDN = [string]$policyDN
       ComputerDomain = [string]$computerSystem.Domain; User = [string]$env:USERNAME; UserDomain = [string]$env:USERDNSDOMAIN }
}
else {
    $computer = "$env:REPERE_FAKEAD_COMPUTER" -split '\.', 2
    $user = "$env:REPERE_FAKEAD_USER" -split '@', 2
    @{ Computer = @($computer[0] | Where-Object { $_ }); ComputerDN = ''; ComputerDomain = $computer[-1]; User = $user[0]; UserDomain = $user[-1] }
}

function Test-SelfAccount([string]$Name, [string]$Domain, [switch]$Computer) {
    # By name, never an empty one. A computer's DN says it better (Get-ComputerGuard).
    $self = $script:Self
    $selfNames = if ($Computer) { $self.Computer } else { $self.User }
    $selfDomain = if ($Computer) { $self.ComputerDomain } else { $self.UserDomain }
    [bool]$Name -and $Domain -eq $selfDomain -and @($selfNames) -contains $Name
}

# A DN has commas of its own, so the roots are separated by semicolons.
$moveRootList = @($MoveRoots -split ';' | ForEach-Object Trim | Where-Object { $_ })
$Settings.Imposed = [bool]$moveRootList.Count
if (-not $Settings.Imposed) { $moveRootList = @(Read-SavedMoveRoot) }

function Read-SavedDomainList([string]$Source) {
    # The domains domaines.json keeps, when they're $Source's: a run on the fake AD and one on a real domain never start
    # on each other's.
    $saved = Read-JsonSetting (Get-SettingPath 'domaines.json') Source, Domains
    if (-not $saved -or "$($saved.Source)" -ne $Source) { return @() }
    @($saved.Domains | ForEach-Object { "$_".Trim() } | Where-Object { $_ } | Select-Object -Unique)
}

function Save-DomainList([string]$Source, [string[]]$Domains) {
    if ((@(Read-SavedDomainList $Source) -join ',') -ceq (@($Domains) -join ',')) { return }
    Save-JsonSetting (Get-SettingPath 'domaines.json') ([ordered]@{ Source = $Source; Domains = @($Domains) }) -Quiet
}

function Get-DefaultDomain([string[]]$Domains) {
    # The user's own domain when it's offered, the first otherwise.
    $own = $Domains | Where-Object { $_ -eq $env:USERDNSDOMAIN } | Select-Object -First 1
    if ($own) { $own } else { $Domains | Select-Object -First 1 }
}

function Show-DomainLookupDialog([string]$Reason, [string]$Domain) {
    # Repère has no list of the forest's domains yet and the forest gave none. Returns 'Retry', 'Continue' or 'Quit'.
    # WPF mustn't take this window's closing for Repère's (it stops the application once its last window closes).
    # 'Continue' when there's nobody to ask (-NonInteractive, as the unit tests start Repère).
    Close-RepereSplash
    if (-not [Environment]::UserInteractive -or ([Environment]::GetCommandLineArgs() -match '^-noni')) { return 'Continue' }
    $app = [System.Windows.Application]::Current
    $mode = $app.ShutdownMode
    $app.ShutdownMode = 'OnExplicitShutdown'
    try {
        $dialog = [System.Windows.Window]::new()
        $dialog.Title = Tr 'Repère'
        $dialog.Icon = [System.Windows.Media.Imaging.BitmapFrame]::Create([Uri]"$PSScriptRoot\compass.ico", 'None', 'OnLoad')
        $dialog.SizeToContent = 'WidthAndHeight'
        $dialog.MinWidth = 460
        $dialog.ResizeMode = 'NoResize'
        $dialog.WindowStartupLocation = 'CenterScreen'
        $dialog.SetResourceReference([System.Windows.Window]::BackgroundProperty, 'R.Bg')
        $dialog.SetResourceReference([System.Windows.Window]::ForegroundProperty, 'R.Text')
        $dialog.Tag = 'Quit'
        $layout = [System.Windows.Markup.XamlReader]::Parse((Expand-Icon @'
<Grid xmlns="http://schemas.microsoft.com/winfx/2006/xaml/presentation" xmlns:x="http://schemas.microsoft.com/winfx/2006/xaml" Margin="20,6,20,18">
  <Grid.ColumnDefinitions><ColumnDefinition Width="Auto"/><ColumnDefinition Width="*"/></Grid.ColumnDefinitions>
  <Grid.RowDefinitions><RowDefinition Height="Auto"/><RowDefinition Height="Auto"/></Grid.RowDefinitions>
  <Border Width="36" Height="36" CornerRadius="8" VerticalAlignment="Top" Margin="0,0,14,0" Background="{DynamicResource R.WarnBg}" TextElement.Foreground="{DynamicResource R.WarnText}">
    <Grid HorizontalAlignment="Center" VerticalAlignment="Center">{{icon:warning:18}}</Grid>
  </Border>
  <StackPanel Grid.Column="1" MaxWidth="390" HorizontalAlignment="Left">
    <TextBlock x:Name="forest_heading" FontSize="15" FontWeight="{DynamicResource R.FontWeightStrong}" TextWrapping="Wrap" Margin="0,0,0,4"/>
    <TextBlock x:Name="forest_message" TextWrapping="Wrap" Foreground="{DynamicResource R.Muted}"/>
  </StackPanel>
  <StackPanel x:Name="forest_buttons" Grid.Row="1" Grid.ColumnSpan="2" Orientation="Horizontal" HorizontalAlignment="Right" Margin="0,20,0,0">
    <Button x:Name="forest_retry" Tag="Retry" MinWidth="90" IsDefault="True" Style="{DynamicResource Btn.Primary}"/>
    <Button x:Name="forest_continue" Tag="Continue" MinWidth="90" Margin="8,0,0,0"/>
    <Button x:Name="forest_quit" MinWidth="90" Margin="8,0,0,0" IsCancel="True"/>
  </StackPanel>
</Grid>
'@))
        $layout.FindName('forest_heading').Text = Tr 'Domaines de la forêt non lus'
        $message = (Tr "Repère n'a pas encore la liste des domaines de la forêt, et Active Directory ne l'a pas donnée : {0}. Réessayez une fois connecté au réseau (ou au VPN), ou continuez avec le domaine {1} seul.") -f $Reason.TrimEnd('.'), $Domain
        $layout.FindName('forest_message').Text = $message
        [System.Windows.Automation.AutomationProperties]::SetName($layout.FindName('forest_message'), $message)
        $retry = $layout.FindName('forest_retry')
        $retry.Content = Tr 'Réessayer'
        $continue = $layout.FindName('forest_continue')
        $continue.Content = (Tr 'Continuer avec {0}') -f $Domain
        if (-not $Domain) { $continue.Visibility = 'Collapsed' }
        $layout.FindName('forest_quit').Content = Tr 'Quitter'
        foreach ($button in $retry, $continue) {
            $button.Add_Click({
                param($button)
                $window = [System.Windows.Window]::GetWindow($button)
                $window.Tag = $button.Tag
                $window.DialogResult = $true
            })
        }
        $dialog.Content = $layout
        Set-WindowChrome $dialog
        $null = $dialog.ShowDialog()
        [string]$dialog.Tag
    }
    finally {
        # The main window, made next, is the application's (Theme.ps1 reads it), and closing it stops Repère again.
        $app.MainWindow = $null
        $app.ShutdownMode = $mode
    }
}

function Resolve-DomainList($Lookup, [string]$Source, [string]$Fallback, [int]$Timeout, [scriptblock]$Restart) {
    # The domains Repère starts on: the lookup's answer when it has come already; otherwise the saved list, which the
    # answer updates later (Watch-DomainLookup); otherwise the answer, waited for up to $Timeout seconds, then
    # Show-DomainLookupDialog. Nothing when the user quits. After an error, Réessayer needs a new lookup ($Restart); one
    # that's only slow is waited for again.
    $script:DomainLookup = $null
    $saved = @(Read-SavedDomainList $Source)
    $answer = Receive-DomainLookup $Lookup
    if (-not $answer -and $saved.Count) {
        $script:DomainLookup = $Lookup
        return $saved
    }
    while ($true) {
        if (-not $answer) { $answer = Receive-DomainLookup $Lookup ($Timeout * 1000) }
        if ($answer -and $answer.Contains('Domains')) {
            Save-DomainList $Source $answer.Domains
            return $answer.Domains
        }
        $reason = if ($answer) { $answer.Error } else { (Tr 'pas de réponse en {0} secondes') -f $Timeout }
        Write-Host ((Tr 'Domaines de la forêt non lus : {0}') -f $reason)
        if ($saved.Count) { return $saved }
        $choice = Show-DomainLookupDialog $reason $Fallback
        if ($choice -eq 'Quit') { return }
        Show-RepereSplash "$PSScriptRoot\compass.png"
        if ($choice -eq 'Continue') {
            if (-not $answer) { $script:DomainLookup = $Lookup }
            return @($Fallback)
        }
        if ($answer) {
            $Lookup = & $Restart
            $answer = $null
        }
    }
}

if (-not $domainList.Count) {
    if ($useFakeAD) {
        # Its first lookup is slow or fails as the UI tests ask. One started above (a computer off a domain) is for an
        # AD Repère doesn't use: left to end on its own.
        $fakeForest = Get-ADForest -Current LoggedOnUser -ErrorAction Stop
        $fakeDomains = @($fakeForest.Domains)
        $script:DomainSource = 'AD fictif'
        $domainFallback = [string]$fakeForest.Name
        $domainLookup = Start-DomainLookup -Fake -Domains $fakeDomains -Delay ([int](Get-TestHook FOREST_DELAY)) -Failure (Get-TestHook FOREST_FAILURE)
        $domainRestart = { Start-DomainLookup -Fake -Domains $fakeDomains }.GetNewClosure()
    }
    else {
        $script:DomainSource = $domainFallback = if ($env:USERDNSDOMAIN) { $env:USERDNSDOMAIN.ToLowerInvariant() } else { "$($computerSystem.Domain)".ToLowerInvariant() }
        $domainLookup = $script:DomainLookup
        $domainRestart = { Start-DomainLookup }
    }
    # The forest answers in less than a second on the network.
    $domainTimeout = if (Get-TestHook FOREST_TIMEOUT) { [int](Get-TestHook FOREST_TIMEOUT) } else { 10 }
    $domainList = @(Resolve-DomainList $domainLookup $script:DomainSource $domainFallback $domainTimeout $domainRestart)
    if (-not $domainList.Count) { exit 0 }
}
$defaultDomain = Get-DefaultDomain $domainList
$showDomains = $domainList.Count -gt 1
Write-Host ((Tr 'Domaines : {0}') -f ($domainList -join ', '))

# Each domain is searched on its own runspace, in parallel. The execution policy isn't passed: Get-ExecutionPolicy would
# load its module first, a tenth of a second of the start.
$searchModule = if ($useFakeAD) { "$PSScriptRoot\FakeAD\FakeAD.psm1" } else { 'ActiveDirectory' }
$searchSessionState = [System.Management.Automation.Runspaces.InitialSessionState]::CreateDefault2()
$searchSessionState.ImportPSModule($searchModule)
# Background reads and changes run on them too, so their number doesn't follow the domains': at least 2, so that a
# forest of one domain doesn't run a search, a read and a change one after the other, and up to 8 so that a cancelled
# query stuck on a DC doesn't hold up the next.
$searchThreadCount = [Math]::Min([Math]::Max($domainList.Count, 2), 4)
$searchPool = [runspacefactory]::CreateRunspacePool($searchThreadCount, 8, $searchSessionState, $Host)
$null = $searchPool.BeginOpen($null, $null)

# {{icon:name}} is replaced by that icon (Theme.ps1). Control names are UI Automation IDs for tests\Test-RepereUI.ps1.
$windowXaml = @'
<Border xmlns="http://schemas.microsoft.com/winfx/2006/xaml/presentation" xmlns:x="http://schemas.microsoft.com/winfx/2006/xaml"
        Background="{DynamicResource R.Bg}" TextElement.Foreground="{DynamicResource R.Text}">
  <Grid>
  <DockPanel>

    <!-- Also the window's title bar (Set-WindowChrome). -->
    <Border x:Name="title_bar" DockPanel.Dock="Top" Background="{DynamicResource R.Chrome}" BorderBrush="{DynamicResource R.Border}" BorderThickness="0,0,0,1" Height="52" Padding="16,0,0,0">
      <Grid>
        <Grid.ColumnDefinitions><ColumnDefinition Width="Auto"/><ColumnDefinition Width="*"/><ColumnDefinition Width="Auto"/><ColumnDefinition Width="Auto"/></Grid.ColumnDefinitions>
        <StackPanel Orientation="Horizontal" VerticalAlignment="Center">
          <Image x:Name="logo" Width="26" Height="26"/>
          <TextBlock Text="Repère" FontSize="17" FontWeight="{DynamicResource R.FontWeightTitle}" VerticalAlignment="Center" Margin="10,0,0,0"/>
          <Border x:Name="fake_ad_badge" Style="{StaticResource Pill.Warn}" VerticalAlignment="Center" Margin="10,0,0,0" Visibility="Collapsed"><TextBlock Text="AD fictif"/></Border>
          <StackPanel Orientation="Horizontal" Margin="24,0,0,0" VerticalAlignment="Center">
            <ToggleButton x:Name="tab_computers" Style="{StaticResource Toggle.Tab}" IsChecked="True" ToolTip="Ordinateurs (Ctrl+1)" AutomationProperties.Name="Ordinateurs">
              <StackPanel Orientation="Horizontal">{{icon:monitor:15}}<TextBlock Text="Ordinateurs" Margin="7,0,0,0"/></StackPanel>
            </ToggleButton>
            <ToggleButton x:Name="tab_users" Style="{StaticResource Toggle.Tab}" Margin="4,0,0,0" ToolTip="Utilisateurs (Ctrl+2)" AutomationProperties.Name="Utilisateurs">
              <StackPanel Orientation="Horizontal">{{icon:user:15}}<TextBlock Text="Utilisateurs" Margin="7,0,0,0"/></StackPanel>
            </ToggleButton>
            <ToggleButton x:Name="tab_groups" Style="{StaticResource Toggle.Tab}" Margin="4,0,0,0" ToolTip="Groupes (Ctrl+3)" AutomationProperties.Name="Groupes">
              <StackPanel Orientation="Horizontal">{{icon:users:15}}<TextBlock Text="Groupes" Margin="7,0,0,0"/></StackPanel>
            </ToggleButton>
            <ToggleButton x:Name="tab_dhcp" Style="{StaticResource Toggle.Tab}" Margin="4,0,0,0" ToolTip="DHCP (Ctrl+4)" AutomationProperties.Name="DHCP">
              <StackPanel Orientation="Horizontal">{{icon:network:15}}<TextBlock Text="DHCP" Margin="7,0,0,0"/></StackPanel>
            </ToggleButton>
          </StackPanel>
        </StackPanel>
        <Button x:Name="settings" AutomationProperties.Name="Paramètres" Grid.Column="2" Style="{StaticResource Btn.Ghost}" VerticalAlignment="Center">
          <StackPanel Orientation="Horizontal">
            {{icon:settings}}<TextBlock Text="Paramètres" Margin="8,0,0,0"/>
            <!-- Shown when a newer Repère is out (Update-ReleaseNotice). -->
            <Ellipse x:Name="settings_update_dot" Width="7" Height="7" Margin="5,0,0,0" VerticalAlignment="Top" Fill="{DynamicResource R.Accent}" Visibility="Collapsed"/>
          </StackPanel>
        </Button>
        <StackPanel x:Name="caption_buttons" Grid.Column="3" Orientation="Horizontal" Margin="12,0,0,0"/>
      </Grid>
    </Border>

    <!-- What an action did (Show-ActionNotice). It covers no row: the page gets shorter by its height while it shows.
         -->
    <Border x:Name="toast" DockPanel.Dock="Bottom" Padding="16,6,8,6" Background="{DynamicResource R.Surface}"
            BorderBrush="{DynamicResource R.BorderStrong}" BorderThickness="0,1,0,0" Visibility="Collapsed">
      <Grid>
        <Grid.ColumnDefinitions><ColumnDefinition Width="Auto"/><ColumnDefinition Width="*"/><ColumnDefinition Width="Auto"/></Grid.ColumnDefinitions>
        <Border x:Name="toast_icon" Width="22" Height="22" CornerRadius="6" VerticalAlignment="Center"/>
        <TextBlock x:Name="action_notice" Grid.Column="1" Margin="10,0,8,0" VerticalAlignment="Center" FontSize="12"
                   TextWrapping="Wrap" TextTrimming="CharacterEllipsis" MaxHeight="34">
          <Run x:Name="toast_title" FontWeight="{DynamicResource R.FontWeightStrong}"/><Run x:Name="toast_text" Foreground="{DynamicResource R.Muted}"/>
        </TextBlock>
        <Button x:Name="toast_close" Grid.Column="2" Style="{StaticResource Btn.Mini}" VerticalAlignment="Center" ToolTip="Fermer" AutomationProperties.Name="Fermer la notification">{{icon:x:12}}</Button>
      </Grid>
    </Border>

    <!-- users_page, groups_page and dhcp_page are filled when first shown. -->
    <Grid>
    <DockPanel x:Name="computers_page">

    <!-- The icon buttons show their label when the window is wide enough (Update-ActionLabel). -->
    <Grid x:Name="action_row" DockPanel.Dock="Top" Margin="{DynamicResource R.ActionRowMargin}">
      <Grid.ColumnDefinitions><ColumnDefinition Width="Auto"/><ColumnDefinition Width="*"/><ColumnDefinition Width="Auto"/></Grid.ColumnDefinitions>
      <StackPanel x:Name="action_bar" Orientation="Horizontal">
        <StackPanel Orientation="Horizontal">
          <Button x:Name="act_rdp" AutomationProperties.Name="Bureau à distance" Style="{StaticResource Btn.Primary}" Tag="6,0,0,6" ToolTip="Un ordinateur à la fois" ToolTipService.ShowOnDisabled="True">
            <StackPanel Orientation="Horizontal">{{icon:monitor}}<TextBlock Text="Bureau à distance" Margin="8,0,0,0"/></StackPanel>
          </Button>
          <Button x:Name="act_remote_more" AutomationProperties.Name="Autres outils à distance" Style="{StaticResource Btn.Primary}" Tag="0,6,6,0" Padding="9,6" Margin="1,0,0,0" ToolTip="Autres outils à distance">
            {{icon:chevron:12}}
            <Button.ContextMenu>
              <ContextMenu>
                <MenuItem x:Name="act_shadow" Header="Prendre la main…"><MenuItem.Icon>{{icon:screenshare}}</MenuItem.Icon></MenuItem>
                <MenuItem x:Name="act_sessions" Header="Utilisateurs connectés…"><MenuItem.Icon>{{icon:user}}</MenuItem.Icon></MenuItem>
                <Separator/>
                <MenuItem x:Name="act_compmgmt" Header="Gestion de l'ordinateur"><MenuItem.Icon>{{icon:sliders}}</MenuItem.Icon></MenuItem>
                <MenuItem x:Name="act_c_share" Header="Ouvrir C$"><MenuItem.Icon>{{icon:folder}}</MenuItem.Icon></MenuItem>
                <MenuItem x:Name="act_pwsh" Header="PowerShell à distance"><MenuItem.Icon>{{icon:terminal}}</MenuItem.Icon></MenuItem>
                <MenuItem x:Name="act_services" Header="Services"><MenuItem.Icon>{{icon:server}}</MenuItem.Icon></MenuItem>
                <MenuItem x:Name="act_events" Header="Observateur d'événements"><MenuItem.Icon>{{icon:list}}</MenuItem.Icon></MenuItem>
                <MenuItem x:Name="act_gpupdate" Header="Forcer les stratégies (gpupdate)"><MenuItem.Icon>{{icon:refresh}}</MenuItem.Icon></MenuItem>
                <Separator/>
                <MenuItem x:Name="act_restart" Header="Redémarrer…"><MenuItem.Icon>{{icon:power}}</MenuItem.Icon></MenuItem>
                <MenuItem x:Name="act_restart_cancel" Header="Annuler le redémarrage"><MenuItem.Icon>{{icon:xcircle}}</MenuItem.Icon></MenuItem>
              </ContextMenu>
            </Button.ContextMenu>
          </Button>
        </StackPanel>
        <Button x:Name="act_ping" AutomationProperties.Name="{Binding Text, ElementName=act_ping_label}" Margin="8,0,0,0" ToolTip="Dans la colonne En ligne, avec l'adresse IP (Ctrl+A pour tous les ordinateurs)" ToolTipService.ShowOnDisabled="True">
          <StackPanel Orientation="Horizontal">{{icon:activity}}<TextBlock x:Name="act_ping_label" Text="Vérifier en ligne" Margin="8,0,0,0"/></StackPanel>
        </Button>
        <Button x:Name="act_specs" AutomationProperties.Name="{Binding Text, ElementName=act_specs_label}" Margin="8,0,0,0" ToolTip="Matériel, Windows et réseau de l'ordinateur (un à la fois)" ToolTipService.ShowOnDisabled="True">
          <StackPanel Orientation="Horizontal">{{icon:cpu}}<TextBlock x:Name="act_specs_label" Text="Caractéristiques" Margin="8,0,0,0"/></StackPanel>
        </Button>
        <Button x:Name="act_toggle" AutomationProperties.Name="{Binding Text, ElementName=act_toggle_text}" Margin="8,0,0,0" ToolTipService.ShowOnDisabled="True">
          <StackPanel Orientation="Horizontal">
            <Grid x:Name="act_toggle_disable_icon">{{icon:ban}}</Grid>
            <Grid x:Name="act_toggle_enable_icon" Visibility="Collapsed">{{icon:checkcircle}}</Grid>
            <TextBlock x:Name="act_toggle_text" Text="Désactiver…" Margin="8,0,0,0"/>
          </StackPanel>
        </Button>
        <Button x:Name="act_edit" AutomationProperties.Name="Modifier la description…" Style="{StaticResource Btn.Icon}" Margin="8,0,0,0" ToolTip="Modifier la description… (F2)" ToolTipService.ShowOnDisabled="True"><StackPanel Orientation="Horizontal">{{icon:pencil}}<TextBlock x:Name="act_edit_label" Text="Description" Margin="8,0,0,0" Visibility="Collapsed"/></StackPanel></Button>
        <Button x:Name="act_move" AutomationProperties.Name="Déplacer vers…" Style="{StaticResource Btn.Icon}" Margin="8,0,0,0" ToolTip="Déplacer vers…" ToolTipService.ShowOnDisabled="True"><StackPanel Orientation="Horizontal">{{icon:move}}<TextBlock x:Name="act_move_label" Text="Déplacer" Margin="8,0,0,0" Visibility="Collapsed"/></StackPanel></Button>
        <Button x:Name="act_groups" AutomationProperties.Name="Groupes…" Style="{StaticResource Btn.Icon}" Margin="8,0,0,0" ToolTip="Groupes… (un ordinateur à la fois)" ToolTipService.ShowOnDisabled="True"><StackPanel Orientation="Horizontal">{{icon:users}}<TextBlock x:Name="act_groups_label" Text="Groupes" Margin="8,0,0,0" Visibility="Collapsed"/></StackPanel></Button>
        <Button x:Name="act_next_name" AutomationProperties.Name="Prochain nom" Style="{StaticResource Btn.Icon}" Margin="8,0,0,0" ToolTip="Prochain nom libre d'une série… (Ctrl+N)"><StackPanel Orientation="Horizontal">{{icon:list}}<TextBlock x:Name="act_next_name_label" Text="Prochain nom" Margin="8,0,0,0" Visibility="Collapsed"/></StackPanel></Button>
        <Button x:Name="act_bitlocker" AutomationProperties.Name="Clés BitLocker…" Style="{StaticResource Btn.Icon}" Margin="8,0,0,0" ToolTip="Clés BitLocker…" ToolTipService.ShowOnDisabled="True"><StackPanel Orientation="Horizontal">{{icon:drivelock}}<TextBlock x:Name="act_bitlocker_label" Text="BitLocker" Margin="8,0,0,0" Visibility="Collapsed"/></StackPanel></Button>
        <Button x:Name="act_laps" AutomationProperties.Name="Mot de passe LAPS…" Style="{StaticResource Btn.Icon}" Margin="8,0,0,0" ToolTip="Mot de passe LAPS…" ToolTipService.ShowOnDisabled="True"><StackPanel Orientation="Horizontal">{{icon:key}}<TextBlock x:Name="act_laps_label" Text="LAPS" Margin="8,0,0,0" Visibility="Collapsed"/></StackPanel></Button>
        <Button x:Name="act_copy" AutomationProperties.Name="Copier le nom" Style="{StaticResource Btn.Icon}" Margin="8,0,0,0" ToolTip="Copier le nom (Ctrl+C)" ToolTipService.ShowOnDisabled="True"><StackPanel Orientation="Horizontal">{{icon:copy}}<TextBlock x:Name="act_copy_label" Text="Copier" Margin="8,0,0,0" Visibility="Collapsed"/></StackPanel></Button>
        <Button x:Name="act_remove" AutomationProperties.Name="Supprimer de l'AD…" Style="{StaticResource Btn.IconDanger}" Margin="8,0,0,0" ToolTip="Supprimer de l'AD… (Suppr)" ToolTipService.ShowOnDisabled="True"><StackPanel Orientation="Horizontal">{{icon:trash}}<TextBlock x:Name="act_remove_label" Text="Supprimer" Margin="8,0,0,0" Visibility="Collapsed"/></StackPanel></Button>
      </StackPanel>
      <TextBlock x:Name="selection_text" Grid.Column="2" Style="{StaticResource Txt.Muted}" VerticalAlignment="Center" Text="Aucune sélection"/>
    </Grid>

    <!-- Above the rows below it (ZIndex), for search_hint. -->
    <Grid DockPanel.Dock="Top" Margin="{DynamicResource R.SearchRowMargin}" Panel.ZIndex="1">
      <Grid.ColumnDefinitions>
        <ColumnDefinition Width="Auto"/><ColumnDefinition Width="10"/><ColumnDefinition Width="*"/><ColumnDefinition Width="10"/>
        <ColumnDefinition Width="Auto"/><ColumnDefinition Width="10"/><ColumnDefinition Width="Auto"/><ColumnDefinition Width="Auto"/>
      </Grid.ColumnDefinitions>
      <StackPanel x:Name="scope_panel" Orientation="Horizontal">
        <ComboBox x:Name="domain" MinWidth="170" Height="{DynamicResource R.BarHeight}" Margin="0,0,6,0" VerticalContentAlignment="Center" ToolTip="Domaine" ItemContainerStyle="{StaticResource Combo.Item}"/>
        <ComboBox x:Name="search_type" MinWidth="210" Height="{DynamicResource R.BarHeight}" VerticalContentAlignment="Center" ItemContainerStyle="{StaticResource Combo.Item}"/>
      </StackPanel>
      <Border x:Name="search_field" Grid.Column="2" Style="{StaticResource Field}" Height="{DynamicResource R.BarHeight}">
        <Grid>
          <Grid.ColumnDefinitions><ColumnDefinition Width="Auto"/><ColumnDefinition Width="2*"/><ColumnDefinition Width="Auto"/><ColumnDefinition Width="3*"/><ColumnDefinition Width="Auto"/></Grid.ColumnDefinitions>
          <Border Margin="12,0,2,0" TextElement.Foreground="{DynamicResource R.Muted}">{{icon:search}}</Border>
          <TextBox x:Name="prefix" Grid.Column="1" Style="{StaticResource Text.Bare}" Tag="Nom contient…" ToolTip="Partie du nom des ordinateurs, ex. ORD- (Ctrl+F)"/>
          <Border x:Name="search_divider" Grid.Column="2" Width="1" Background="{DynamicResource R.Border}" Margin="4,9"/>
          <TextBox x:Name="search_term" Grid.Column="3" Style="{StaticResource Text.Bare}" Tag="Description (ex. accueil)" ToolTip="Une partie de la description"/>
          <Button x:Name="recent_searches" Grid.Column="4" Style="{StaticResource Btn.Mini}" Margin="0,0,5,0" ToolTip="Recherches récentes (↓)" AutomationProperties.Name="Recherches récentes">
            {{icon:history:15}}
            <Button.ContextMenu><ContextMenu x:Name="recent_menu"/></Button.ContextMenu>
          </Button>
        </Grid>
      </Border>
      <Button x:Name="advanced" AutomationProperties.Name="{Binding Text, ElementName=advanced_text}" Grid.Column="4" Height="{DynamicResource R.BarHeight}" Padding="12,0" ToolTip="Recherche avancée : emplacement, état, système, dernière connexion">
        <StackPanel Orientation="Horizontal">{{icon:sliders}}<TextBlock x:Name="advanced_text" Text="Avancée" Margin="8,0,0,0"/></StackPanel>
      </Button>
      <!-- Buttons rather than lists: a list's drop-down would close this popup. -->
      <Popup x:Name="advanced_popup" Grid.Column="4" PlacementTarget="{Binding ElementName=advanced}" Placement="Custom" StaysOpen="False" AllowsTransparency="True">
        <Border x:Name="advanced_panel" Style="{StaticResource Card}" Padding="14" MinWidth="380" Margin="0,4,10,10">
          <Border.Effect><DropShadowEffect BlurRadius="14" ShadowDepth="3" Opacity="0.25"/></Border.Effect>
          <!-- Scrolls when there's little room under Avancée, at a large text size (Set-AdvancedPopupRoom). -->
          <ScrollViewer x:Name="advanced_scroll" VerticalScrollBarVisibility="Auto" HorizontalScrollBarVisibility="Disabled" Focusable="False">
          <StackPanel>
            <TextBlock FontWeight="{DynamicResource R.FontWeightStrong}" Margin="2,0,0,10" Text="Recherche avancée"/>
            <TextBlock Style="{StaticResource Txt.Muted}" Margin="2,0,0,6" Text="Emplacement"/>
            <Border BorderBrush="{DynamicResource R.Border}" BorderThickness="1" CornerRadius="6" Height="{DynamicResource R.ControlHeight}">
              <Grid>
                <Grid.ColumnDefinitions><ColumnDefinition Width="*"/><ColumnDefinition Width="*"/><ColumnDefinition Width="*"/></Grid.ColumnDefinitions>
                <RadioButton x:Name="advanced_scope_all" GroupName="advanced_scope" Style="{StaticResource Toggle.Seg}" Tag="5,0,0,5" Padding="10,0" Content="Partout"/>
                <RadioButton x:Name="advanced_scope_ou" GroupName="advanced_scope" Style="{StaticResource Toggle.Seg}" Grid.Column="1" Padding="10,0" Content="Une OU"/>
                <RadioButton x:Name="advanced_scope_name" GroupName="advanced_scope" Style="{StaticResource Toggle.Seg}" Grid.Column="2" Tag="0,5,5,0" Padding="10,0" Content="OU nommées"/>
              </Grid>
            </Border>
            <Grid x:Name="advanced_ou_row" Margin="0,8,0,0" Visibility="Collapsed">
              <Grid.ColumnDefinitions><ColumnDefinition Width="Auto"/><ColumnDefinition Width="*"/><ColumnDefinition Width="Auto"/></Grid.ColumnDefinitions>
              <Border Margin="2,0,8,0" VerticalAlignment="Center" TextElement.Foreground="{DynamicResource R.Muted}">{{icon:folder:14}}</Border>
              <TextBlock x:Name="advanced_ou_text" Grid.Column="1" VerticalAlignment="Center" TextTrimming="CharacterEllipsis"/>
              <Button x:Name="advanced_ou_pick" Grid.Column="2" Margin="8,0,0,0" Content="Choisir…" ToolTip="Choisir l'OU où chercher"/>
            </Grid>
            <Grid x:Name="advanced_name_row" Margin="0,8,0,0" Visibility="Collapsed">
              <Grid.ColumnDefinitions><ColumnDefinition Width="Auto"/><ColumnDefinition Width="*"/></Grid.ColumnDefinitions>
              <TextBlock Style="{StaticResource Txt.Muted}" Margin="2,0,8,0" VerticalAlignment="Center" Text="Nom commence par"/>
              <TextBox x:Name="advanced_ou_name" Grid.Column="1" AutomationProperties.Name="Nom des OU commence par"/>
            </Grid>
            <TextBlock x:Name="advanced_scope_note" Style="{StaticResource Txt.Faint}" FontSize="12" Margin="0,6,0,0" Padding="2,0,0,0" TextWrapping="Wrap" Visibility="Collapsed"
                       Width="{Binding ActualWidth, ElementName=advanced_footer}" Text="Et les OU qu'elles contiennent."/>
            <TextBlock Style="{StaticResource Txt.Muted}" Margin="2,14,0,6" Text="Compte"/>
            <Border BorderBrush="{DynamicResource R.Border}" BorderThickness="1" CornerRadius="6" Height="{DynamicResource R.ControlHeight}">
              <Grid>
                <Grid.ColumnDefinitions><ColumnDefinition Width="*"/><ColumnDefinition Width="*"/><ColumnDefinition Width="*"/></Grid.ColumnDefinitions>
                <RadioButton x:Name="advanced_state_all" GroupName="advanced_state" Style="{StaticResource Toggle.Seg}" Tag="5,0,0,5" Padding="10,0" Content="Tous"/>
                <RadioButton x:Name="advanced_state_enabled" GroupName="advanced_state" Style="{StaticResource Toggle.Seg}" Grid.Column="1" Padding="10,0" Content="Activés"/>
                <RadioButton x:Name="advanced_state_disabled" GroupName="advanced_state" Style="{StaticResource Toggle.Seg}" Grid.Column="2" Tag="0,5,5,0" Padding="10,0" Content="Désactivés"/>
              </Grid>
            </Border>
            <TextBlock Style="{StaticResource Txt.Muted}" Margin="2,14,0,6" Text="Système contient"/>
            <Border Style="{StaticResource Field}" Height="{DynamicResource R.ControlHeight}">
              <TextBox x:Name="advanced_system" Style="{StaticResource Text.Bare}" Tag="ex. Windows 10, Server" AutomationProperties.Name="Système contient"/>
            </Border>
            <Grid Margin="2,14,0,6">
              <Grid.ColumnDefinitions><ColumnDefinition Width="*"/><ColumnDefinition Width="Auto"/></Grid.ColumnDefinitions>
              <TextBlock Style="{StaticResource Txt.Muted}" Text="Dernière connexion il y a"/>
              <!-- AD updates lastLogonTimestamp only every 9 to 14 days. -->
              <TextBlock Grid.Column="1" Style="{StaticResource Txt.Faint}" FontSize="12" Margin="12,0,0,0" VerticalAlignment="Bottom" Text="à 2 semaines près"/>
            </Grid>
            <Border BorderBrush="{DynamicResource R.Border}" BorderThickness="1" CornerRadius="6" Height="{DynamicResource R.ControlHeight}">
              <Grid>
                <Grid.ColumnDefinitions><ColumnDefinition Width="*"/><ColumnDefinition Width="*"/><ColumnDefinition Width="*"/></Grid.ColumnDefinitions>
                <RadioButton x:Name="advanced_logon_any" GroupName="advanced_logon" Style="{StaticResource Toggle.Seg}" Tag="5,0,0,5" Padding="10,0" Content="Peu importe"/>
                <RadioButton x:Name="advanced_logon_atleast" GroupName="advanced_logon" Style="{StaticResource Toggle.Seg}" Grid.Column="1" Padding="10,0" Content="Plus de"/>
                <RadioButton x:Name="advanced_logon_less" GroupName="advanced_logon" Style="{StaticResource Toggle.Seg}" Grid.Column="2" Tag="0,5,5,0" Padding="10,0" Content="Moins de"/>
              </Grid>
            </Border>
            <Grid x:Name="advanced_logon_amount" Margin="0,8,0,0">
              <Grid.ColumnDefinitions><ColumnDefinition Width="96"/><ColumnDefinition Width="*"/></Grid.ColumnDefinitions>
              <TextBox x:Name="advanced_logon_number" MaxLength="3" AutomationProperties.Name="Durée"/>
              <Border Grid.Column="1" Margin="8,0,0,0" BorderBrush="{DynamicResource R.Border}" BorderThickness="1" CornerRadius="6" Height="{DynamicResource R.ControlHeight}">
                <Grid>
                  <Grid.ColumnDefinitions><ColumnDefinition Width="*"/><ColumnDefinition Width="*"/><ColumnDefinition Width="*"/><ColumnDefinition Width="*"/></Grid.ColumnDefinitions>
                  <RadioButton x:Name="advanced_logon_unit0" GroupName="advanced_unit" Style="{StaticResource Toggle.Seg}" Tag="5,0,0,5" Padding="8,0" Content="jours"/>
                  <RadioButton x:Name="advanced_logon_unit1" GroupName="advanced_unit" Style="{StaticResource Toggle.Seg}" Grid.Column="1" Padding="8,0" Content="semaines"/>
                  <RadioButton x:Name="advanced_logon_unit2" GroupName="advanced_unit" Style="{StaticResource Toggle.Seg}" Grid.Column="2" Padding="8,0" Content="mois"/>
                  <RadioButton x:Name="advanced_logon_unit3" GroupName="advanced_unit" Style="{StaticResource Toggle.Seg}" Grid.Column="3" Tag="0,5,5,0" Padding="8,0" Content="ans"/>
                </Grid>
              </Border>
            </Grid>
            <CheckBox x:Name="advanced_logon_never" Margin="2,10,0,0" Content="Inclure « Jamais »"/>
            <Grid x:Name="advanced_footer" Margin="0,14,0,0">
              <Grid.ColumnDefinitions><ColumnDefinition Width="Auto"/><ColumnDefinition Width="*" MinWidth="16"/><ColumnDefinition Width="Auto"/></Grid.ColumnDefinitions>
              <Button x:Name="advanced_reset" Style="{StaticResource Btn.Ghost}" Content="Réinitialiser" ToolTip="Retirer tous les critères"/>
              <Button x:Name="advanced_search" Grid.Column="2" Style="{StaticResource Btn.Primary}" Content="Rechercher"/>
            </Grid>
          </StackPanel>
          </ScrollViewer>
        </Border>
      </Popup>
      <Button x:Name="button" AutomationProperties.Name="Rechercher" Grid.Column="6" Style="{StaticResource Btn.Primary}" Height="{DynamicResource R.BarHeight}" IsDefault="True" ToolTip="Entrée, ou F5 pour relancer la dernière recherche">
        <StackPanel Orientation="Horizontal">{{icon:search}}<TextBlock Text="Rechercher" Margin="8,0,0,0"/></StackPanel>
      </Button>
      <Button x:Name="cancel_search" Grid.Column="7" Height="{DynamicResource R.BarHeight}" Margin="8,0,0,0" Visibility="Collapsed" Content="Annuler" ToolTip="Arrêter la recherche (Échap)"/>
      <!-- What a search is missing (Show-SearchHint), over the row below and letting its clicks through. -->
      <Canvas Grid.Column="2" Grid.ColumnSpan="6" VerticalAlignment="Bottom" Height="0" IsHitTestVisible="False">
        <Border x:Name="search_hint" Canvas.Top="6" Visibility="Collapsed" Padding="10,5" CornerRadius="6" BorderThickness="1"
                Background="{DynamicResource R.DangerBg}" BorderBrush="{DynamicResource R.DangerBorder}">
          <Border.Effect><DropShadowEffect BlurRadius="10" ShadowDepth="2" Opacity="0.2"/></Border.Effect>
          <TextBlock x:Name="search_hint_text" Foreground="{DynamicResource R.DangerText}" FontSize="12" TextWrapping="Wrap"/>
        </Border>
      </Canvas>
    </Grid>

    <Grid DockPanel.Dock="Top" Margin="{DynamicResource R.ResultsBarMargin}">
      <Grid.ColumnDefinitions><ColumnDefinition Width="Auto"/><ColumnDefinition Width="*"/><ColumnDefinition Width="Auto"/></Grid.ColumnDefinitions>
      <StackPanel Orientation="Horizontal" VerticalAlignment="Center">
        <TextBlock Text="Ordinateurs" FontSize="15" FontWeight="{DynamicResource R.FontWeightTitle}"/>
        <TextBlock x:Name="results_scope" Style="{StaticResource Txt.Muted}" VerticalAlignment="Center" Margin="8,0,0,0"/>
      </StackPanel>
      <StackPanel Grid.Column="2" Orientation="Horizontal">
        <Button x:Name="export" AutomationProperties.Name="Exporter" Height="{DynamicResource R.ControlHeight}" Margin="0,0,8,0" IsEnabled="False" ToolTip="Enregistrer les ordinateurs affichés en CSV (pour Excel)" ToolTipService.ShowOnDisabled="True">
          <StackPanel Orientation="Horizontal">{{icon:download}}<TextBlock Text="Exporter" Margin="8,0,0,0"/></StackPanel>
        </Button>
        <Button x:Name="columns" AutomationProperties.Name="Colonnes" Height="{DynamicResource R.ControlHeight}" Margin="0,0,8,0" ToolTip="Afficher ou masquer des colonnes (ou clic droit sur un en-tête)">
          <StackPanel Orientation="Horizontal">{{icon:columns}}<TextBlock Text="Colonnes" Margin="8,0,0,0"/></StackPanel>
        </Button>
        <ToggleButton x:Name="column_filters" AutomationProperties.Name="{Binding Text, ElementName=column_filters_text}" Height="{DynamicResource R.ControlHeight}" Margin="0,0,8,0" ToolTip="Afficher ou masquer les filtres dans les en-têtes des colonnes">
          <StackPanel Orientation="Horizontal">{{icon:filter}}<TextBlock x:Name="column_filters_text" Text="Filtres" Margin="8,0,0,0"/></StackPanel>
        </ToggleButton>
        <Border Style="{StaticResource Field}" Width="260" Height="{DynamicResource R.ControlHeight}">
          <Grid>
            <Grid.ColumnDefinitions><ColumnDefinition Width="Auto"/><ColumnDefinition Width="*"/></Grid.ColumnDefinitions>
            <Border Margin="11,0,2,0" TextElement.Foreground="{DynamicResource R.Muted}">{{icon:filter:14}}</Border>
            <TextBox x:Name="filter" Grid.Column="1" Style="{StaticResource Text.Bare}" Tag="Filtrer les résultats"/>
          </Grid>
        </Border>
      </StackPanel>
    </Grid>

    <!-- The names no domain had, each as it was searched: without its domain or a trailing $. -->
    <Border x:Name="results_not_found" DockPanel.Dock="Top" Visibility="Collapsed" Margin="16,0,16,10" Padding="12,6" CornerRadius="8" BorderThickness="1"
            Background="{DynamicResource R.WarnBg}" BorderBrush="{DynamicResource R.WarnBorder}">
      <Grid>
        <Grid.ColumnDefinitions><ColumnDefinition Width="Auto"/><ColumnDefinition Width="*"/><ColumnDefinition Width="Auto"/></Grid.ColumnDefinitions>
        <Border Margin="0,0,8,0" TextElement.Foreground="{DynamicResource R.WarnText}">{{icon:warning}}</Border>
        <TextBlock x:Name="results_not_found_text" Grid.Column="1" Foreground="{DynamicResource R.WarnText}" TextTrimming="CharacterEllipsis" VerticalAlignment="Center"
                   ToolTip="Les noms tels que cherchés : sans domaine (DEMO\, .demo.local) ni $ final"/>
        <Button x:Name="results_not_found_copy" Grid.Column="2" Style="{StaticResource Btn.Warn}" Margin="12,-2,0,-2"
                ToolTip="Copier les introuvables, un par ligne" AutomationProperties.Name="Copier">
          <StackPanel Orientation="Horizontal">{{icon:copy:13}}<TextBlock Text="Copier" Margin="6,0,0,0"/></StackPanel>
        </Button>
      </Grid>
    </Border>

    <Border DockPanel.Dock="Bottom" Padding="{DynamicResource R.StatusPadding}">
      <Grid>
        <Grid.ColumnDefinitions><ColumnDefinition Width="Auto"/><ColumnDefinition Width="*"/></Grid.ColumnDefinitions>
        <StackPanel Orientation="Horizontal">
          <!-- Empty until the first search: « 0 ordinateur » would read as a search that found nothing. -->
          <TextBlock x:Name="results_count" Style="{StaticResource Txt.Muted}" FontSize="12"/>
          <!-- In its own text so the count stays as the tests read it. -->
          <TextBlock x:Name="search_time" Style="{StaticResource Txt.Faint}" FontSize="12" Margin="4,0,0,0"/>
          <Button x:Name="results_show_all" Style="{StaticResource Btn.Ghost}" Visibility="Collapsed" Margin="8,-4,0,-4" Padding="8,2" MinHeight="0" FontSize="12"
                  Foreground="{DynamicResource R.AccentText}" Content="Tout afficher" ToolTip="La même recherche, sans limite : peut prendre un moment"/>
        </StackPanel>
        <TextBlock x:Name="status_hint" Grid.Column="1" Margin="16,0,0,0" Style="{StaticResource Txt.Faint}" FontSize="12" HorizontalAlignment="Right"
                   TextTrimming="CharacterEllipsis" Text="Clic droit sur un ordinateur : toutes les actions"/>
      </Grid>
    </Border>

    <Border Style="{StaticResource Card}" Margin="16,0">
      <Grid>
        <DataGrid x:Name="data_grid" AutoGenerateColumns="False" IsReadOnly="True" CanUserSortColumns="True" CanUserResizeColumns="True"
                  CanUserReorderColumns="True" CanUserAddRows="False" CanUserDeleteRows="False" SelectionMode="Extended" SelectionUnit="FullRow"
                  GridLinesVisibility="Horizontal" HorizontalGridLinesBrush="{DynamicResource R.Border}" HeadersVisibility="Column"
                  Background="Transparent" RowBackground="Transparent" Foreground="{DynamicResource R.Text}" BorderThickness="0" RowHeight="{DynamicResource R.RowHeight}" Margin="1"
                  CellStyle="{StaticResource Grid.Cell}" ColumnHeaderStyle="{StaticResource Grid.Header}"
                  EnableRowVirtualization="True" VirtualizingPanel.VirtualizationMode="Recycling">
          <!-- What a screen reader says of a row: its name, not every property of its object. -->
          <DataGrid.RowStyle>
            <Style TargetType="DataGridRow" BasedOn="{StaticResource Grid.Row}"><Setter Property="AutomationProperties.Name" Value="{Binding ComputerName}"/></Style>
          </DataGrid.RowStyle>
          <DataGrid.Columns>
            <DataGridTemplateColumn Header="Compte" SortMemberPath="Disabled" Width="105">
              <DataGridTemplateColumn.CellStyle><Style TargetType="DataGridCell" BasedOn="{StaticResource Grid.Cell}"><Setter Property="AutomationProperties.Name"><Setter.Value><Binding Path="Disabled"><Binding.TargetNullValue>Activé</Binding.TargetNullValue></Binding></Setter.Value></Setter></Style></DataGridTemplateColumn.CellStyle>
              <DataGridTemplateColumn.CellTemplate>
                <DataTemplate>
                  <!-- The row holds a single value, Disabled: null for an enabled computer. The icons sit in a text
                       block so that screen readers read Activé or Désactivé. The texts are between tags, not in Value
                       or TargetNullValue attributes, so that they're translated (Language.ps1). -->
                  <TextBlock x:Name="CellTextBlock" HorizontalAlignment="Center" VerticalAlignment="Center">
                    <AutomationProperties.Name><Binding Path="Disabled"><Binding.TargetNullValue>Activé</Binding.TargetNullValue></Binding></AutomationProperties.Name>
                    <TextBlock.Style>
                      <Style TargetType="TextBlock">
                        <Setter Property="Foreground" Value="{DynamicResource R.DangerText}"/>
                        <Setter Property="ToolTip"><Setter.Value>Compte désactivé dans l'AD</Setter.Value></Setter>
                        <Style.Triggers>
                          <DataTrigger Binding="{Binding Disabled}" Value="{x:Null}">
                            <Setter Property="Foreground" Value="{DynamicResource R.Muted}"/><Setter Property="ToolTip"><Setter.Value>Compte activé dans l'AD</Setter.Value></Setter>
                          </DataTrigger>
                        </Style.Triggers>
                      </Style>
                    </TextBlock.Style>
                    <InlineUIContainer BaselineAlignment="Center">
                      <Grid>
                        <Grid>
                          <Grid.Style>
                            <Style TargetType="Grid">
                              <Setter Property="Visibility" Value="Collapsed"/>
                              <Style.Triggers><DataTrigger Binding="{Binding Disabled}" Value="{x:Null}"><Setter Property="Visibility" Value="Visible"/></DataTrigger></Style.Triggers>
                            </Style>
                          </Grid.Style>
                          {{icon:monitorcheck:18}}
                        </Grid>
                        <Grid>
                          <Grid.Style>
                            <Style TargetType="Grid">
                              <Style.Triggers><DataTrigger Binding="{Binding Disabled}" Value="{x:Null}"><Setter Property="Visibility" Value="Collapsed"/></DataTrigger></Style.Triggers>
                            </Style>
                          </Grid.Style>
                          {{icon:monitoroff:18}}
                        </Grid>
                      </Grid>
                    </InlineUIContainer>
                  </TextBlock>
                </DataTemplate>
              </DataGridTemplateColumn.CellTemplate>
            </DataGridTemplateColumn>
            <DataGridTextColumn Header="Nom" Binding="{Binding ComputerName}" SortMemberPath="ComputerName" Width="110" ElementStyle="{StaticResource Grid.Text.Strong}"/>
            <DataGridTemplateColumn Header="Description" SortMemberPath="Description" Width="2*">
              <DataGridTemplateColumn.CellStyle><Style TargetType="DataGridCell" BasedOn="{StaticResource Grid.Cell}"><Setter Property="AutomationProperties.Name"><Setter.Value><Binding Path="Description"><Binding.TargetNullValue>Aucune description</Binding.TargetNullValue></Binding></Setter.Value></Setter></Style></DataGridTemplateColumn.CellStyle>
              <DataGridTemplateColumn.CellTemplate>
                <DataTemplate>
                  <TextBlock>
                    <TextBlock.Text><Binding Path="Description"><Binding.TargetNullValue>Aucune description</Binding.TargetNullValue></Binding></TextBlock.Text>
                    <TextBlock.Style>
                      <Style TargetType="TextBlock" BasedOn="{StaticResource Grid.Text}">
                        <Style.Triggers>
                          <DataTrigger Binding="{Binding Description}" Value="{x:Null}">
                            <Setter Property="Foreground" Value="{DynamicResource R.Faint}"/><Setter Property="FontStyle" Value="Italic"/>
                          </DataTrigger>
                        </Style.Triggers>
                      </Style>
                    </TextBlock.Style>
                  </TextBlock>
                </DataTemplate>
              </DataGridTemplateColumn.CellTemplate>
            </DataGridTemplateColumn>
            <DataGridTemplateColumn Header="Dernière connexion" SortMemberPath="LastLogon" Width="160">
              <DataGridTemplateColumn.CellStyle><Style TargetType="DataGridCell" BasedOn="{StaticResource Grid.Cell}"><Setter Property="AutomationProperties.Name" Value="{Binding LastLogonAgo}"/></Style></DataGridTemplateColumn.CellStyle>
              <DataGridTemplateColumn.HeaderStyle>
                <Style TargetType="DataGridColumnHeader" BasedOn="{StaticResource Grid.Header}">
                  <Setter Property="ToolTip"><Setter.Value>À 2 semaines près</Setter.Value></Setter>
                </Style>
              </DataGridTemplateColumn.HeaderStyle>
              <DataGridTemplateColumn.CellTemplate>
                <DataTemplate>
                  <TextBlock Text="{Binding LastLogonAgo}">
                    <TextBlock.ToolTip><Binding Path="LastLogonTip"><Binding.TargetNullValue>Jamais</Binding.TargetNullValue></Binding></TextBlock.ToolTip>
                    <TextBlock.Style>
                      <Style TargetType="TextBlock" BasedOn="{StaticResource Grid.Text}">
                        <Style.Triggers>
                          <DataTrigger Binding="{Binding IsStale}" Value="True"><Setter Property="Foreground" Value="{DynamicResource R.WarnText}"/></DataTrigger>
                        </Style.Triggers>
                      </Style>
                    </TextBlock.Style>
                  </TextBlock>
                </DataTemplate>
              </DataGridTemplateColumn.CellTemplate>
            </DataGridTemplateColumn>
            <DataGridTemplateColumn Header="Système" SortMemberPath="OSBuild" Width="130">
              <DataGridTemplateColumn.CellStyle><Style TargetType="DataGridCell" BasedOn="{StaticResource Grid.Cell}"><Setter Property="AutomationProperties.Name"><Setter.Value><Binding Path="OSShort"><Binding.TargetNullValue>Inconnu</Binding.TargetNullValue></Binding></Setter.Value></Setter></Style></DataGridTemplateColumn.CellStyle>
              <DataGridTemplateColumn.CellTemplate>
                <DataTemplate>
                  <!-- « Inconnu » when AD doesn't know (never logged on). Sorted by build. -->
                  <TextBlock ToolTip="{Binding OSTip}">
                    <TextBlock.Text><Binding Path="OSShort"><Binding.TargetNullValue>Inconnu</Binding.TargetNullValue></Binding></TextBlock.Text>
                    <TextBlock.Style>
                      <Style TargetType="TextBlock" BasedOn="{StaticResource Grid.Text}">
                        <Style.Triggers>
                          <DataTrigger Binding="{Binding IsOutdated}" Value="True"><Setter Property="Foreground" Value="{DynamicResource R.WarnText}"/></DataTrigger>
                          <DataTrigger Binding="{Binding OSShort}" Value="{x:Null}">
                            <Setter Property="Foreground" Value="{DynamicResource R.Faint}"/><Setter Property="FontStyle" Value="Italic"/>
                          </DataTrigger>
                        </Style.Triggers>
                      </Style>
                    </TextBlock.Style>
                  </TextBlock>
                </DataTemplate>
              </DataGridTemplateColumn.CellTemplate>
            </DataGridTemplateColumn>
            <DataGridTextColumn Header="Domaine" Binding="{Binding Domain}" SortMemberPath="Domain" Width="150" ElementStyle="{StaticResource Grid.Text}"/>
            <DataGridTemplateColumn Header="Emplacement" SortMemberPath="ShortPath" Width="2*">
              <DataGridTemplateColumn.CellStyle><Style TargetType="DataGridCell" BasedOn="{StaticResource Grid.Cell}"><Setter Property="AutomationProperties.Name" Value="{Binding OUPath}"/><Style.Triggers><DataTrigger Binding="{Binding OUPath}" Value=""><Setter Property="AutomationProperties.Name" Value="—"/></DataTrigger></Style.Triggers></Style></DataGridTemplateColumn.CellStyle>
              <DataGridTemplateColumn.CellTemplate>
                <DataTemplate>
                  <TextBlock Text="{Binding OUPath}" Style="{StaticResource Grid.Text}">
                    <TextBlock.ToolTip>
                      <ToolTip>
                        <StackPanel>
                          <TextBlock FontWeight="{DynamicResource R.FontWeightStrong}">
                            <TextBlock.Text><MultiBinding StringFormat="{}{0} › {1}"><Binding Path="Domain"/><Binding Path="OUPath"/></MultiBinding></TextBlock.Text>
                          </TextBlock>
                          <TextBlock Text="{Binding DistinguishedName}" FontSize="11.5" Margin="0,3,0,0" Opacity="0.75"/>
                        </StackPanel>
                      </ToolTip>
                    </TextBlock.ToolTip>
                  </TextBlock>
                </DataTemplate>
              </DataGridTemplateColumn.CellTemplate>
            </DataGridTemplateColumn>
            <!-- Shown and filled by Vérifier en ligne. The address reads as « ✔ 10.0.1.11 » for UI Automation (Online).
                 -->
            <DataGridTemplateColumn Header="En ligne" SortMemberPath="Online" Width="250">
              <DataGridTemplateColumn.CellStyle><Style TargetType="DataGridCell" BasedOn="{StaticResource Grid.Cell}"><Setter Property="AutomationProperties.Name" Value="{Binding Online, TargetNullValue=—}"/></Style></DataGridTemplateColumn.CellStyle>
              <DataGridTemplateColumn.CellTemplate>
                <DataTemplate>
                  <StackPanel Orientation="Horizontal" VerticalAlignment="Center" Margin="12,0" ToolTip="{Binding OnlineTip}">
                    <StackPanel.Style>
                      <Style TargetType="StackPanel">
                        <Style.Triggers><DataTrigger Binding="{Binding Online}" Value="{x:Null}"><Setter Property="Visibility" Value="Collapsed"/></DataTrigger></Style.Triggers>
                      </Style>
                    </StackPanel.Style>
                    <Border CornerRadius="9" Padding="7,1,9,1" VerticalAlignment="Center" BorderThickness="1">
                      <Border.Style>
                        <Style TargetType="Border">
                          <Setter Property="Background" Value="{DynamicResource R.Control}"/><Setter Property="BorderBrush" Value="{DynamicResource R.Border}"/>
                          <Setter Property="TextElement.Foreground" Value="{DynamicResource R.Muted}"/>
                          <Style.Triggers>
                            <DataTrigger Binding="{Binding IsOnline}" Value="True">
                              <Setter Property="Background" Value="{DynamicResource R.SuccessBg}"/><Setter Property="BorderBrush" Value="{DynamicResource R.SuccessBorder}"/>
                              <Setter Property="TextElement.Foreground" Value="{DynamicResource R.SuccessText}"/>
                            </DataTrigger>
                            <DataTrigger Binding="{Binding IsOnline}" Value="False">
                              <Setter Property="Background" Value="{DynamicResource R.DangerBg}"/><Setter Property="BorderBrush" Value="{DynamicResource R.DangerBorder}"/>
                              <Setter Property="TextElement.Foreground" Value="{DynamicResource R.DangerText}"/>
                            </DataTrigger>
                          </Style.Triggers>
                        </Style>
                      </Border.Style>
                      <StackPanel Orientation="Horizontal">
                        <Ellipse Width="7" Height="7" Margin="0,0,6,0" VerticalAlignment="Center" Fill="{Binding (TextElement.Foreground), RelativeSource={RelativeSource Self}}"/>
                        <TextBlock Text="{Binding OnlineLabel}" FontSize="11.5" FontWeight="{DynamicResource R.FontWeightStrong}" VerticalAlignment="Center"/>
                      </StackPanel>
                    </Border>
                    <TextBlock Text="{Binding OnlineAddress}" AutomationProperties.Name="{Binding Online}" Style="{StaticResource Grid.Text}" Margin="8,0,0,0"
                               Foreground="{DynamicResource R.Muted}"/>
                  </StackPanel>
                </DataTemplate>
              </DataGridTemplateColumn.CellTemplate>
            </DataGridTemplateColumn>
          </DataGrid.Columns>
          <DataGrid.ContextMenu>
            <!-- A group is enabled while one of its items is (Update-MenuItem). Accès rapide goes above them
                 (QuickAccess.ps1). Propriétés… has the info icon: in Accès rapide, the computer's would look like
                 Bureau à distance's. -->
            <ContextMenu>
              <MenuItem x:Name="menu_group_ad" Header="Active Directory" HeaderTemplate="{StaticResource Menu.GroupHeader}"><MenuItem.Icon>{{icon:user}}</MenuItem.Icon>
                <MenuItem x:Name="menu_properties" Header="Propriétés…" FontWeight="{DynamicResource R.FontWeightStrong}"><MenuItem.InputGestureText>Alt+Entrée</MenuItem.InputGestureText><MenuItem.Icon>{{icon:info}}</MenuItem.Icon></MenuItem>
                <Separator />
                <MenuItem x:Name="menu_edit_description" Header="Modifier la description…" InputGestureText="F2"><MenuItem.Icon>{{icon:pencil}}</MenuItem.Icon></MenuItem>
                <MenuItem x:Name="menu_move" Header="Déplacer vers…"><MenuItem.Icon>{{icon:move}}</MenuItem.Icon></MenuItem>
                <MenuItem x:Name="menu_groups" Header="Groupes…"><MenuItem.Icon>{{icon:users}}</MenuItem.Icon></MenuItem>
                <MenuItem x:Name="menu_groups_add" Header="Ajouter à un groupe…"><MenuItem.Icon>{{icon:userplus}}</MenuItem.Icon></MenuItem>
                <MenuItem x:Name="menu_groups_remove" Header="Retirer d'un groupe…"><MenuItem.Icon>{{icon:userminus}}</MenuItem.Icon></MenuItem>
                <MenuItem x:Name="menu_next_name" Header="Prochain nom de cette série…" InputGestureText="Ctrl+N"><MenuItem.Icon>{{icon:list}}</MenuItem.Icon></MenuItem>
                <MenuItem x:Name="menu_enable" Header="Activer"><MenuItem.Icon>{{icon:checkcircle}}</MenuItem.Icon></MenuItem>
                <MenuItem x:Name="menu_disable" Header="Désactiver…"><MenuItem.Icon>{{icon:ban}}</MenuItem.Icon></MenuItem>
                <Separator />
                <MenuItem x:Name="menu_remove" Header="Supprimer de l'AD…"><MenuItem.InputGestureText>Suppr</MenuItem.InputGestureText><MenuItem.Icon>{{icon:trash}}</MenuItem.Icon></MenuItem>
              </MenuItem>
              <MenuItem x:Name="menu_group_keys" Header="Clés et mots de passe" HeaderTemplate="{StaticResource Menu.GroupHeader}"><MenuItem.Icon>{{icon:key}}</MenuItem.Icon>
                <MenuItem x:Name="menu_bitlocker" Header="Clés BitLocker…"><MenuItem.Icon>{{icon:drivelock}}</MenuItem.Icon></MenuItem>
                <MenuItem x:Name="menu_laps" Header="Mot de passe LAPS…"><MenuItem.Icon>{{icon:key}}</MenuItem.Icon></MenuItem>
              </MenuItem>
              <MenuItem x:Name="menu_group_remote" Header="Outils à distance" HeaderTemplate="{StaticResource Menu.GroupHeader}"><MenuItem.Icon>{{icon:monitor}}</MenuItem.Icon>
                <MenuItem x:Name="menu_rdp" Header="Bureau à distance"><MenuItem.Icon>{{icon:monitor}}</MenuItem.Icon></MenuItem>
                <MenuItem x:Name="menu_shadow" Header="Prendre la main…"><MenuItem.Icon>{{icon:screenshare}}</MenuItem.Icon></MenuItem>
                <MenuItem x:Name="menu_sessions" Header="Utilisateurs connectés…"><MenuItem.Icon>{{icon:user}}</MenuItem.Icon></MenuItem>
                <MenuItem x:Name="menu_ping" Header="Vérifier en ligne"><MenuItem.Icon>{{icon:activity}}</MenuItem.Icon></MenuItem>
                <MenuItem x:Name="menu_specs" Header="Caractéristiques…"><MenuItem.Icon>{{icon:cpu}}</MenuItem.Icon></MenuItem>
                <Separator />
                <MenuItem x:Name="menu_compmgmt" Header="Gestion de l'ordinateur"><MenuItem.Icon>{{icon:sliders}}</MenuItem.Icon></MenuItem>
                <MenuItem x:Name="menu_c_share" Header="Ouvrir C$"><MenuItem.Icon>{{icon:folder}}</MenuItem.Icon></MenuItem>
                <MenuItem x:Name="menu_pwsh" Header="PowerShell à distance"><MenuItem.Icon>{{icon:terminal}}</MenuItem.Icon></MenuItem>
                <MenuItem x:Name="menu_services" Header="Services"><MenuItem.Icon>{{icon:server}}</MenuItem.Icon></MenuItem>
                <MenuItem x:Name="menu_events" Header="Observateur d'événements"><MenuItem.Icon>{{icon:list}}</MenuItem.Icon></MenuItem>
                <Separator />
                <MenuItem x:Name="menu_gpupdate" Header="Forcer les stratégies (gpupdate)"><MenuItem.Icon>{{icon:refresh}}</MenuItem.Icon></MenuItem>
              </MenuItem>
              <MenuItem x:Name="menu_group_restart" Header="Redémarrage" HeaderTemplate="{StaticResource Menu.GroupHeader}"><MenuItem.Icon>{{icon:power}}</MenuItem.Icon>
                <MenuItem x:Name="menu_restart" Header="Redémarrer…"><MenuItem.Icon>{{icon:power}}</MenuItem.Icon></MenuItem>
                <MenuItem x:Name="menu_restart_cancel" Header="Annuler le redémarrage"><MenuItem.Icon>{{icon:xcircle}}</MenuItem.Icon></MenuItem>
              </MenuItem>
              <MenuItem x:Name="menu_group_copy" Header="Copier" HeaderTemplate="{StaticResource Menu.GroupHeader}"><MenuItem.Icon>{{icon:copy}}</MenuItem.Icon>
                <MenuItem x:Name="menu_copy" Header="Copier le nom" InputGestureText="Ctrl+C"><MenuItem.Icon>{{icon:copy}}</MenuItem.Icon></MenuItem>
                <MenuItem x:Name="menu_copy_one_line" Header="Copier les noms sur une ligne"/>
                <MenuItem x:Name="menu_copy_rows" Header="Copier les lignes"><MenuItem.InputGestureText>Ctrl+Maj+C</MenuItem.InputGestureText></MenuItem>
              </MenuItem>
            </ContextMenu>
          </DataGrid.ContextMenu>
        </DataGrid>
        <!-- Shown when the grid has no row (Update-EmptyState). Only the links take clicks: the rest lets them through
             to the grid. -->
        <StackPanel x:Name="grid_empty" HorizontalAlignment="Center" VerticalAlignment="Center" Margin="16,30,16,0">
          <Border HorizontalAlignment="Center" TextElement.Foreground="{DynamicResource R.Faint}" IsHitTestVisible="False">{{icon:search:28}}</Border>
          <TextBlock x:Name="grid_empty_text" Style="{StaticResource Txt.Muted}" HorizontalAlignment="Center" TextAlignment="Center" TextWrapping="Wrap" Margin="0,8,0,0" IsHitTestVisible="False"
                     Text="Entrez une partie d'un nom ou une description, puis Rechercher."/>
          <TextBlock x:Name="grid_empty_criteria" Style="{StaticResource Txt.Faint}" HorizontalAlignment="Center" TextAlignment="Center" TextWrapping="Wrap" MaxWidth="640" FontSize="12"
                     Margin="0,4,0,0" Visibility="Collapsed" IsHitTestVisible="False"/>
          <StackPanel Orientation="Horizontal" HorizontalAlignment="Center" Margin="0,10,0,0">
            <TextBlock x:Name="grid_empty_all_domains" Visibility="Collapsed" Margin="8,0">
              <Hyperlink x:Name="grid_empty_all_domains_link" AutomationProperties.AutomationId="grid_empty_all_domains_link"><Run Text="Chercher dans tous les domaines"/></Hyperlink>
            </TextBlock>
            <TextBlock x:Name="grid_empty_no_advanced" Visibility="Collapsed" Margin="8,0">
              <Hyperlink x:Name="grid_empty_no_advanced_link" AutomationProperties.AutomationId="grid_empty_no_advanced_link"><Run Text="Retirer les critères avancés"/></Hyperlink>
            </TextBlock>
            <TextBlock x:Name="grid_empty_clear_filter" Visibility="Collapsed" Margin="8,0">
              <Hyperlink x:Name="grid_empty_clear_filter_link" AutomationProperties.AutomationId="grid_empty_clear_filter_link"><Run Text="Effacer le filtre"/></Hyperlink>
            </TextBlock>
          </StackPanel>
        </StackPanel>
      </Grid>
    </Border>
    </DockPanel>
    <ContentControl x:Name="users_page" Visibility="Collapsed" Focusable="False"/>
    <ContentControl x:Name="groups_page" Visibility="Collapsed" Focusable="False"/>
    <ContentControl x:Name="dhcp_page" Visibility="Collapsed" Focusable="False"/>
    </Grid>
  </DockPanel>

  </Grid>
</Border>
'@

$root = [System.Windows.Markup.XamlReader]::Parse((Expand-Icon $windowXaml))

# The .ico, so that Windows takes the size drawn for each place rather than shrinking a large image. Read whole as they
# load (OnLoad): otherwise WPF keeps the files open while Repère runs, and an update can't replace them.
$windowIcon = [System.Windows.Media.Imaging.BitmapFrame]::Create([Uri]"$PSScriptRoot\compass.ico", 'None', 'OnLoad')
$script:logoImage = [System.Windows.Media.Imaging.BitmapFrame]::Create([Uri]"$PSScriptRoot\compass.png", 'None', 'OnLoad')
$win = [System.Windows.Window]::new()
$win.Title = Tr 'Repère'
$win.Icon = $windowIcon
$win.Add_ContentRendered({ param($window) Close-RepereSplash $window })
# The first of its Closing handlers, so it asks before the others. They all still run when it cancels: those that stop
# something check Cancel.
$win.Add_Closing({ param($window, $e) if (-not (Confirm-RepereExit)) { $e.Cancel = $true } })
# What a pin of the taskbar button starts: Repère with its options, not PowerShell.
$script:relaunchCommand = try { Get-RepereRelaunchCommand (Get-Process -Id $PID).Path $PSCommandPath $PSBoundParameters }
catch { Write-Verbose "Pinning not set up: $_" }
$win.Add_SourceInitialized({
    if (-not $script:relaunchCommand) { return }
    try { Set-RepereRelaunch $script:win $script:relaunchCommand (Get-RepereTaskbarIcon "$PSScriptRoot\compass.ico") }
    catch { Write-Verbose "Pinning not set up: $_" }
})
$win.Width = 1180
$win.Height = 760
$win.MinHeight = 520
function Get-MainMinWidth([bool]$ShowDomains) {
    # Wide enough for the action bar and the search row. It grows with the text size (Set-WindowMinSize) and with a
    # wider font (Update-ActionLabel).
    if ($ShowDomains) { 1142 } else { 1122 }
}
$win.MinWidth = Get-MainMinWidth $showDomains
# Its size and page as it was closed, but centered on the screen Repère was launched on, not where it was closed.
$windowSettingPath = Get-SettingPath 'fenetre.json'
$windowSetting = Read-JsonSetting $windowSettingPath Width, Height, Maximized, Page
# Centered at the size its minimum will have at the text size chosen: a larger text would otherwise widen it past its
# screen's right edge.
$placement = Get-WindowPlacement $windowSetting (Get-CursorWorkArea (Get-RepereLaunchCursor)) $win.Width $win.Height `
    ($win.MinWidth * $script:Appearance.TextScale) ($win.MinHeight * $script:Appearance.TextScale)
$win.WindowStartupLocation = 'Manual'
$win.Left = $placement.Left
$win.Top = $placement.Top
$win.Width = $placement.Width
$win.Height = $placement.Height
if ($placement.Maximized) { $win.WindowState = 'Maximized' }
$win.SetResourceReference([System.Windows.Window]::BackgroundProperty, 'R.Bg')
$win.Content = $root
$root.FindName('logo').Source = $script:logoImage
Set-WindowChrome $win -TitleBar $root.FindName('title_bar') -ButtonHost $root.FindName('caption_buttons')

function Show-Page([string]$Name) {
    # The other three pages are built the first time they're shown. Entrée searches on the page shown: the computers'
    # Rechercher is the window's default button only on theirs.
    $users = $Name -eq 'users'
    $groups = $Name -eq 'groups'
    $dhcp = $Name -eq 'dhcp'
    if ($users -and -not $script:UserPage.Root) { Initialize-UserPage $script:root.FindName('users_page') }
    if ($groups -and -not $script:GroupPage.Root) { Initialize-GroupPage $script:root.FindName('groups_page') }
    if ($dhcp -and -not $script:DhcpPage.Root) { Initialize-DhcpPage $script:root.FindName('dhcp_page') }
    $script:UserPage.Shown = $users
    $script:GroupPage.Shown = $groups
    $script:DhcpPage.Shown = $dhcp
    $computers = -not $users -and -not $groups -and -not $dhcp
    $script:root.FindName('computers_page').Visibility = ConvertTo-Visibility $computers
    $script:root.FindName('users_page').Visibility = ConvertTo-Visibility $users
    $script:root.FindName('groups_page').Visibility = ConvertTo-Visibility $groups
    $script:root.FindName('dhcp_page').Visibility = ConvertTo-Visibility $dhcp
    $script:pageChanging = $true
    try {
        $script:root.FindName('tab_computers').IsChecked = $computers
        $script:root.FindName('tab_users').IsChecked = $users
        $script:root.FindName('tab_groups').IsChecked = $groups
        $script:root.FindName('tab_dhcp').IsChecked = $dhcp
    }
    finally { $script:pageChanging = $false }
    $script:searchButton.IsDefault = $computers
    # Changed from the keyboard, the page would keep the outline of the last one's part (Couleurs window).
    Clear-ColorPart
    $focus = if ($users) { $script:UserPage.Root.FindName('user_query') } elseif ($groups) { $script:GroupPage.Root.FindName('group_query') }
             elseif ($dhcp) { $script:DhcpPage.Root.FindName('dhcp_query') } else { $script:textBoxPrefix }
    # Reads its servers the first time it shows.
    if ($dhcp) { Enter-DhcpPage }
    $null = $focus.Focus()
}

$pageChanging = $false
function Register-PageTab($Root) {
    # Checked and Unchecked rather than Click, which a screen reader's toggle doesn't raise. Unchecked: the tab of the
    # page already shown, ticked again by Show-Page, whose own changes don't count.
    $change = {
        param($tab)
        if (-not $script:pageChanging) { Show-Page ($tab.Name -replace '^tab_') }
    }
    foreach ($name in 'tab_computers', 'tab_users', 'tab_groups', 'tab_dhcp') {
        $Root.FindName($name).Add_Checked($change)
        $Root.FindName($name).Add_Unchecked($change)
    }
}
Register-PageTab $root
Register-ThemeFollow $win

# An error in an event handler is said in a toast instead of closing the window.
$win.Dispatcher.Add_UnhandledException({
    $e = $args[1]
    Write-Host ((Tr 'Erreur : {0}') -f $e.Exception.Message)
    $e.Handled = $true
    try { Show-ActionNotice (Tr 'Erreur') "✖ $($e.Exception.Message)" $e.Exception.Message }
    catch { Write-Host ((Tr 'Erreur : {0}') -f $_) }
})

if ($useFakeAD) {
    $win.Title = Tr 'Repère (AD fictif)'
    $root.FindName('fake_ad_badge').Visibility = 'Visible'
}

$actionNotice  = $root.FindName('action_notice')
$toast         = $root.FindName('toast')
$toastTitle    = $root.FindName('toast_title')
$toastIcon     = $root.FindName('toast_icon')
$toastText     = $root.FindName('toast_text')
$settingsButton = $root.FindName('settings')

function ConvertTo-Visibility([bool]$Visible) {
    if ($Visible) { [System.Windows.Visibility]::Visible } else { [System.Windows.Visibility]::Collapsed }
}

$settingsButton.Add_Click({ Show-SettingsWindow })

function Open-ButtonMenu($Button) {
    $Button.ContextMenu.PlacementTarget = $Button
    $Button.ContextMenu.Placement = 'Bottom'
    $Button.ContextMenu.IsOpen = $true
}

. "$PSScriptRoot\ComputerPage.ps1"

# The pages' keys, then the page shown's.
$win.Add_KeyDown({
    $e = $args[1]
    $pages = @{ D1 = 'computers'; NumPad1 = 'computers'; D2 = 'users'; NumPad2 = 'users'; D3 = 'groups'; NumPad3 = 'groups'; D4 = 'dhcp'; NumPad4 = 'dhcp' }
    if ([System.Windows.Input.Keyboard]::Modifiers -eq [System.Windows.Input.ModifierKeys]::Control -and $pages.ContainsKey([string]$e.Key)) {
        Show-Page $pages[[string]$e.Key]
        $e.Handled = $true
        return
    }
    if ($script:UserPage.Shown) {
        Invoke-PageKey $script:UserPage $e
        return
    }
    if ($script:GroupPage.Shown) {
        Invoke-PageKey $script:GroupPage $e
        return
    }
    if ($script:DhcpPage.Shown) {
        Invoke-DhcpKey $e
        return
    }
    # Avancée's popup first: its keyboard can be back in the window, after the OU tree.
    if ($e.Key -eq 'Escape' -and $script:AdvancedSearchUi.Parts.Popup.IsOpen) {
        $script:AdvancedSearchUi.Parts.Popup.IsOpen = $false
        $e.Handled = $true
    }
    elseif ($e.Key -eq 'Escape' -and $script:search.Current) {
        Stop-Search
        $e.Handled = $true
    }
    elseif ($e.Key -eq 'F' -and [System.Windows.Input.Keyboard]::Modifiers -eq [System.Windows.Input.ModifierKeys]::Control) {
        $box = Get-SearchBox
        $null = $box.Focus()
        $box.SelectAll()
        $e.Handled = $true
    }
    elseif ($e.Key -eq 'F5' -and -not $script:search.Current) {
        Invoke-Search
        $e.Handled = $true
    }
    # Past the pages' keys above, so it's the Ordinateurs page's alone.
    elseif ($e.Key -eq 'N' -and [System.Windows.Input.Keyboard]::Modifiers -eq [System.Windows.Input.ModifierKeys]::Control) {
        & $script:actions.NextName
        $e.Handled = $true
    }
})

function Show-Dialog {
    # A small window over the main one, which waits for it. With -OkText, OK closes the dialog, then runs -OnOk with
    # -State (plus State.TextBox with -WithTextBox); without it, there's only Fermer. -AltText / -OnAlt and -OtherText /
    # -OnOther are a second and a third way to go on. -Names: the computers concerned, as chips. -Details: a read-only
    # box, to select and copy. -Content: any element of the caller's (-Width: the room it needs). -TypeToConfirm: OK only once that's typed.
    # -PickFrom: a list in -Content whose ticks OK acts on, so OK waits for one. For UI Automation, the message reads as
    # one text: heading, names, then message.
    param(
        [string]$Title,
        [string]$Message,
        [string]$Heading,
        [string[]]$Names,
        [string]$Icon = 'info',
        [ValidateSet('accent', 'danger', 'warn', 'success')] [string]$Tone = 'accent',
        [string]$OkText,
        [scriptblock]$OnOk,
        [string]$AltText,
        [scriptblock]$OnAlt,
        [string]$OtherText,
        [scriptblock]$OnOther,
        [hashtable]$State = @{},
        [switch]$WithTextBox,
        [string]$Text,
        [string]$Details,
        [string]$DetailsLabel,
        [System.Windows.UIElement]$Content,
        [int]$Width,
        [string]$MessageName,
        [switch]$CancelIsDefault,
        [string]$TypeToConfirm,
        [System.Windows.Controls.ListBox]$PickFrom,
        [System.Windows.Window]$Owner
    )

    $Heading = ConvertTo-FrenchError $Heading
    $Message = ConvertTo-FrenchError $Message
    $MessageName = ConvertTo-FrenchError $MessageName
    $Details = ConvertTo-FrenchError $Details

    if (-not $PSBoundParameters.ContainsKey('Tone') -and $Message) {
        if ($Message.StartsWith('✖')) { $Tone, $Icon = 'danger', 'xcircle' }
        elseif ($Message.StartsWith('✔')) { $Tone, $Icon = 'success', 'checkcircle' }
    }

    $dialog = [System.Windows.Window]::new()
    $dialog.Title = $Title
    $dialog.Icon = $windowIcon
    $dialog.Owner = if ($Owner) { $Owner } else { $win }
    # So that a 55-character BitLocker recovery password fits on one line.
    $dialog.Width = if ($Width) { $Width } elseif ($Details -or $Content) { 660 } else { 460 }
    $dialog.SizeToContent = 'Height'
    $dialog.ResizeMode = 'NoResize'
    $dialog.ShowInTaskbar = $false
    $dialog.WindowStartupLocation = 'CenterOwner'
    $dialog.SetResourceReference([System.Windows.Window]::BackgroundProperty, 'R.Bg')
    $dialog.SetResourceReference([System.Windows.Window]::ForegroundProperty, 'R.Text')

    $colors = @{
        accent  = 'R.Selection', 'R.AccentText'
        danger  = 'R.DangerBg', 'R.DangerText'
        warn    = 'R.WarnBg', 'R.WarnText'
        success = 'R.SuccessBg', 'R.SuccessText'
    }[$Tone]
    $x = { param($value) ConvertTo-XamlValue $value }
    $chips = if ($Names) {
        $shown = @($Names | Select-Object -First 15 | ForEach-Object {
            "<Border Style=`"{StaticResource Pill.Key}`" Margin=`"0,0,6,6`"><TextBlock Text=`"$(& $x $_)`"/></Border>"
        })
        if ($Names.Count -gt 15) { $shown += "<TextBlock Style=`"{StaticResource Txt.Muted}`" FontSize=`"12`" VerticalAlignment=`"Center`" Margin=`"2,0,0,6`" Text=`"$(& $x ((Tr 'et {0} autres') -f ($Names.Count - 15)))`"/>" }
        "<WrapPanel Margin=`"0,10,0,0`">$($shown -join '')</WrapPanel>"
    }
    $layout = [System.Windows.Markup.XamlReader]::Parse((Expand-Icon @"
<Grid xmlns="http://schemas.microsoft.com/winfx/2006/xaml/presentation" xmlns:x="http://schemas.microsoft.com/winfx/2006/xaml" Margin="20,6,20,18">
  <Grid.ColumnDefinitions><ColumnDefinition Width="Auto"/><ColumnDefinition Width="*"/></Grid.ColumnDefinitions>
  <Border Width="36" Height="36" CornerRadius="8" VerticalAlignment="Top" Margin="0,0,14,0" Background="{DynamicResource $($colors[0])}" TextElement.Foreground="{DynamicResource $($colors[1])}">
    <Grid HorizontalAlignment="Center" VerticalAlignment="Center">{{icon:$($Icon):18}}</Grid>
  </Border>
  <StackPanel x:Name="dialog_body" Grid.Column="1">
    <TextBlock x:Name="dialog_heading" FontSize="15" FontWeight="{DynamicResource R.FontWeightStrong}" TextWrapping="Wrap" Margin="0,0,0,4"/>
    <TextBlock x:Name="dialog_message" TextWrapping="Wrap"/>
    $chips
  </StackPanel>
</Grid>
"@))
    $body = $layout.FindName('dialog_body')
    $headingBlock = $layout.FindName('dialog_heading')
    $messageBlock = $layout.FindName('dialog_message')
    if ($Heading) {
        $headingBlock.Text = $Heading
        $messageBlock.SetResourceReference([System.Windows.Controls.TextBlock]::ForegroundProperty, 'R.Muted')
    }
    else { $headingBlock.Visibility = 'Collapsed' }
    $messageBlock.Text = $Message
    if (-not $Message) { $messageBlock.Visibility = 'Collapsed' }
    $fullText = if ($MessageName) { $MessageName } else { @($Heading, $(if ($Names) { Format-ComputerList $Names }), $Message | Where-Object { $_ }) -join "`n`n" }
    [System.Windows.Automation.AutomationProperties]::SetName($messageBlock, $fullText)
    # Kept in UI Automation, as the window's text, even when only the heading shows.
    if (-not $Message) {
        $messageBlock.Visibility = 'Visible'
        $messageBlock.Height = 0
    }

    if ($Content) {
        if ($Content -is [System.Windows.FrameworkElement]) { $Content.Margin = '0,14,0,0' }
        $null = $body.Children.Add($Content)
    }
    if ($Details) {
        if ($DetailsLabel) {
            $label = [System.Windows.Controls.TextBlock]::new()
            $label.Text = $DetailsLabel
            $label.SetResourceReference([System.Windows.FrameworkElement]::StyleProperty, 'Txt.Label')
            $label.TextWrapping = 'Wrap'
            $label.VerticalAlignment = 'Center'
            $labelRow = [System.Windows.Controls.DockPanel]::new()
            $labelRow.Margin = '0,14,0,6'
            $null = $labelRow.Children.Add($label)
            $null = $body.Children.Add($labelRow)
        }
        $detailsBox = [System.Windows.Controls.TextBox]::new()
        $detailsBox.Name = 'dialog_details'
        $detailsBox.Text = $Details
        $detailsBox.IsReadOnly = $true
        $detailsBox.AcceptsReturn = $true
        $detailsBox.TextWrapping = 'Wrap'
        $detailsBox.FontFamily = 'Consolas'
        $detailsBox.MaxHeight = 320
        $detailsBox.Padding = '10,8'
        $detailsBox.VerticalContentAlignment = 'Top'
        $detailsBox.VerticalScrollBarVisibility = 'Auto'
        $detailsBox.Margin = if ($DetailsLabel) { '0' } else { '0,14,0,0' }
        $null = $body.Children.Add($detailsBox)
    }
    if ($WithTextBox) {
        $textBox = [System.Windows.Controls.TextBox]::new()
        $textBox.Name = 'dialog_text'
        $textBox.Text = $Text
        $textBox.Margin = '0,14,0,0'
        $null = $body.Children.Add($textBox)
        $State.TextBox = $textBox
        $dialog.Tag = $textBox
        $dialog.Add_ContentRendered({ param($window) $null = $window.Tag.Focus(); $window.Tag.SelectAll() })
    }

    # When a risky action keeps Annuler as the default, its own button is red.
    $cancelFirst = $CancelIsDefault -or -not $OkText
    $buttons = [System.Windows.Controls.StackPanel]::new()
    $buttons.Orientation = 'Horizontal'
    $buttons.HorizontalAlignment = 'Right'
    $buttons.Margin = '0,20,0,0'
    if ($OkText) {
        $okButton = [System.Windows.Controls.Button]::new()
        $okButton.Name = 'dialog_ok'
        $okButton.Content = $OkText
        $okButton.MinWidth = 90
        $okButton.IsDefault = -not $cancelFirst
        $okButton.SetResourceReference([System.Windows.FrameworkElement]::StyleProperty, $(if ($cancelFirst) { 'Btn.Danger' } else { 'Btn.Primary' }))
        $okButton.Add_Click({ param($button) [System.Windows.Window]::GetWindow($button).DialogResult = $true })
        # Its keys always there: strict mode refuses one that isn't.
        $okButton.CommandParameter = @{ Expected = $TypeToConfirm; Pick = $PickFrom; Busy = $false }
        $null = $buttons.Children.Add($okButton)
        if ($PickFrom) {
            $PickFrom.Add_SelectionChanged({ param($list) Update-DialogOk $list })
            $okButton.IsEnabled = $PickFrom.SelectedItems.Count -gt 0
        }
        if ($TypeToConfirm) {
            $label = [System.Windows.Controls.TextBlock]::new()
            $label.Text = (Tr 'Pour confirmer, tapez {0} :') -f $TypeToConfirm
            $label.SetResourceReference([System.Windows.FrameworkElement]::StyleProperty, 'Txt.Label')
            $label.Margin = '0,14,0,6'
            $null = $body.Children.Add($label)
            $confirmBox = [System.Windows.Controls.TextBox]::new()
            $confirmBox.Name = 'dialog_confirm'
            [System.Windows.Automation.AutomationProperties]::SetName($confirmBox, $label.Text)
            $confirmBox.Add_TextChanged({ param($box) Update-DialogOk $box })
            $null = $body.Children.Add($confirmBox)
            $okButton.IsEnabled = $false
            $dialog.Add_ContentRendered({ $null = $confirmBox.Focus() }.GetNewClosure())
        }
    }
    if ($OkText -and $AltText) {
        $altButton = [System.Windows.Controls.Button]::new()
        $altButton.Name = 'dialog_alt'
        $altButton.Content = $AltText
        $altButton.MinWidth = 90
        $altButton.Margin = '8,0,0,0'
        $altButton.CommandParameter = $State
        $altButton.Add_Click({
            param($button)
            $button.CommandParameter.ChoseAlt = $true
            [System.Windows.Window]::GetWindow($button).DialogResult = $false
        })
        $null = $buttons.Children.Add($altButton)
    }
    if ($OkText -and $OtherText) {
        $otherButton = [System.Windows.Controls.Button]::new()
        $otherButton.Name = 'dialog_other'
        $otherButton.Content = $OtherText
        $otherButton.MinWidth = 90
        $otherButton.Margin = '8,0,0,0'
        $otherButton.CommandParameter = $State
        $otherButton.Add_Click({
            param($button)
            $button.CommandParameter.ChoseOther = $true
            [System.Windows.Window]::GetWindow($button).DialogResult = $false
        })
        $null = $buttons.Children.Add($otherButton)
    }
    $cancelButton = [System.Windows.Controls.Button]::new()
    $cancelButton.Name = 'dialog_cancel'
    $cancelButton.Content = if ($OkText) { Tr 'Annuler' } else { Tr 'Fermer' }
    $cancelButton.MinWidth = 90
    $cancelButton.Margin = '8,0,0,0'
    $cancelButton.IsCancel = $true
    $cancelButton.IsDefault = $cancelFirst
    if ($cancelFirst) { $cancelButton.SetResourceReference([System.Windows.FrameworkElement]::StyleProperty, 'Btn.Primary') }
    $null = $buttons.Children.Add($cancelButton)
    $null = $body.Children.Add($buttons)
    $buttons.Name = 'dialog_buttons'
    # The dialog's width is fixed, and a larger text or a wider font can need more.
    $dialog.Add_Loaded({ param($window) Update-DialogButtonWidth $window })
    $dialog.Content = $layout
    Set-WindowChrome $dialog

    # While it's open, a search that ends waits before replacing the rows it acts on.
    $script:search.Dialogs++
    try { $confirmed = $dialog.ShowDialog() }
    finally { $script:search.Dialogs-- }
    # By key: strict mode refuses one that isn't there read as a property.
    if ($confirmed -and $OnOk) { & $OnOk $State }
    elseif ($OnAlt -and $State['ChoseAlt']) { & $OnAlt $State }
    elseif ($OnOther -and $State['ChoseOther']) { & $OnOther $State }
}

function Update-DialogOk([System.Windows.DependencyObject]$Part, [Nullable[bool]]$Busy) {
    # Enables OK when what -TypeToConfirm and -PickFrom ask for is done. -Busy $true, then $false: something the dialog
    # runs starts, then ends, and OK waits for it whatever is typed or ticked.
    $dialog = [System.Windows.Window]::GetWindow($Part)
    if (-not $dialog) { return }
    $ok = [System.Windows.LogicalTreeHelper]::FindLogicalNode($dialog, 'dialog_ok')
    if (-not $ok) { return }
    if ($null -ne $Busy) { $ok.CommandParameter['Busy'] = $Busy }
    $confirm = [System.Windows.LogicalTreeHelper]::FindLogicalNode($dialog, 'dialog_confirm')
    $typed = -not $confirm -or "$($confirm.Text)".Trim() -eq $ok.CommandParameter['Expected']
    $pick = $ok.CommandParameter['Pick']
    $ok.IsEnabled = -not $ok.CommandParameter['Busy'] -and $typed -and (-not $pick -or $pick.SelectedItems.Count -gt 0)
}

function Update-DialogButtonWidth([System.Windows.Window]$Dialog) {
    # Widens the dialog by what its buttons lack, and keeps it centered within its screen. The font and the scale were
    # only just given to it (Register-UiText, on the same Loaded), hence the new layout first.
    $row = [System.Windows.LogicalTreeHelper]::FindLogicalNode($Dialog, 'dialog_buttons')
    if (-not $row -or -not $row.Parent) { return }
    $Dialog.UpdateLayout()
    $needed = 0.0
    foreach ($button in $row.Children) { $needed += $button.DesiredSize.Width }
    $missing = $needed - $row.Parent.ActualWidth
    if ($missing -le 0) { return }
    $before = $Dialog.ActualWidth
    Set-WindowContentWidth $Dialog ([Math]::Ceiling($before + $missing * $script:UiScale.ScaleX))
    if (-not [double]::IsNaN($Dialog.Left)) { $Dialog.Left -= [Math]::Max(0, $Dialog.MinWidth - $before) / 2 }
    Set-WindowInWorkArea $Dialog
}

function Format-ComputerList([string[]]$Lines) {
    $text = ($Lines | Select-Object -First 15) -join "`n"
    if ($Lines.Count -gt 15) { $text += "`n" + ((Tr '… et {0} autres') -f ($Lines.Count - 15)) }
    $text
}

function New-ReportList([string[]]$Lines) {
    # A row per line, and Copier for all of them. Lines like « ✖ ORD-07 : protégé contre la suppression accidentelle »,
    # « ⚠ jdupont : … » (a change that may have been made: Get-WriteUnsureText) or « ✔ ORD-09 (avec 2 objets enfants) ».
    # Only the rows in view are laid out: hundreds would freeze the window. Its styles by DynamicResource: no window's
    # resources are needed to build it.
    $content = [System.Windows.Markup.XamlReader]::Parse((Expand-Icon @'
<StackPanel xmlns="http://schemas.microsoft.com/winfx/2006/xaml/presentation" xmlns:x="http://schemas.microsoft.com/winfx/2006/xaml">
  <Border Style="{DynamicResource Card}" ClipToBounds="True">
    <ItemsControl x:Name="report_lines" AutomationProperties.Name="Compte rendu" Focusable="False" VirtualizingPanel.ScrollUnit="Pixel">
      <ItemsControl.Template>
        <ControlTemplate TargetType="ItemsControl">
          <ScrollViewer MaxHeight="320" VerticalScrollBarVisibility="Auto" CanContentScroll="True"><ItemsPresenter/></ScrollViewer>
        </ControlTemplate>
      </ItemsControl.Template>
      <ItemsControl.ItemsPanel>
        <ItemsPanelTemplate><VirtualizingStackPanel/></ItemsPanelTemplate>
      </ItemsControl.ItemsPanel>
    </ItemsControl>
  </Border>
  <Button x:Name="report_copy" Style="{DynamicResource Btn.Ghost}" Padding="8,2" MinHeight="0" FontSize="12" Margin="0,8,0,0" HorizontalAlignment="Left"
          ToolTip="Copier toutes les lignes" AutomationProperties.Name="Copier toutes les lignes">
    <StackPanel Orientation="Horizontal">{{icon:copy:14}}<TextBlock Text="Copier" Margin="6,0,0,0"/></StackPanel>
  </Button>
</StackPanel>
'@))
    $list = $content.FindName('report_lines')
    $looks = @{ '✖' = 'xcircle', 'R.DangerText'; '⚠' = 'warning', 'R.WarnText'; '✔' = 'checkcircle', 'R.SuccessText'; '' = 'info', 'R.Muted' }
    $templates = @{}
    foreach ($line in $Lines) {
        $mark = if ($line -match '^[✖⚠✔]') { $Matches[0] } else { '' }
        if (-not $templates.ContainsKey($mark)) {
            $icon, $color = $looks[$mark]
            $templates[$mark] = [System.Windows.Markup.XamlReader]::Parse((Expand-Icon @"
<DataTemplate xmlns="http://schemas.microsoft.com/winfx/2006/xaml/presentation">
  <Border BorderBrush="{DynamicResource R.Border}" BorderThickness="0,0,0,1" Padding="12,9">
    <Grid>
      <Grid.ColumnDefinitions><ColumnDefinition Width="Auto"/><ColumnDefinition Width="Auto"/><ColumnDefinition Width="*"/></Grid.ColumnDefinitions>
      <Border VerticalAlignment="Top" Margin="0,1,10,0" TextElement.Foreground="{DynamicResource $color}">{{icon:$($icon):16}}</Border>
      <TextBlock Grid.Column="1" FontWeight="{DynamicResource R.FontWeightStrong}" TextWrapping="Wrap" MaxWidth="260" Margin="0,0,10,0"/>
      <TextBlock Grid.Column="2" Style="{DynamicResource Txt.Muted}" TextWrapping="Wrap"/>
    </Grid>
  </Border>
</DataTemplate>
"@))
        }
        $row = $templates[$mark].LoadContent()
        $name, $detail = Split-ReportLine $line.Substring($mark.Length).Trim()
        $nameBlock = $row.Child.Children[1]
        $nameBlock.Text = $name
        $row.Child.Children[2].Text = $detail
        if (-not $detail) {
            $nameBlock.MaxWidth = [double]::PositiveInfinity
            [System.Windows.Controls.Grid]::SetColumnSpan($nameBlock, 2)
        }
        # A screen reader would say the row's type.
        [System.Windows.Automation.AutomationProperties]::SetName($row, $line)
        $null = $list.Items.Add($row)
    }
    $copy = $content.FindName('report_copy')
    $copy.CommandParameter = $Lines -join "`r`n"
    $copy.Add_Click({ param($button) Show-CopyFeedback $button (Set-ClipboardText $button.CommandParameter) })
    $content
}

function Split-ReportLine([string]$Text) {
    # The name, which may hold spaces, and what's said of it: after « : », or in brackets at the end.
    if ($Text -match '^(?<name>.+?)\s*:\s+(?<detail>.+)$' -or $Text -match '^(?<name>.+?)\s+(?<detail>\(.+\))$') { return $Matches.name, $Matches.detail }
    $Text, ''
}

function Show-ActionReport([string[]]$Lines, [string]$Title, [System.Windows.Window]$Owner, [string]$Many, [string[]]$Outcome) {
    # A notice when everything went well; otherwise a dialog, failures first, so a long list can't hide them. A line
    # marked ⚠ is a change that may have been made (its DC didn't answer in time): the dialog then says to check, not
    # that it failed. $Many: the notice for several lines ({0}: how many). $Outcome: the notice's heading, what was done
    # rather than the action's name (« Activé » for one line, « Activés » for several).
    $Lines = @($Lines | ForEach-Object { ConvertTo-FrenchError $_ })
    $failed = @($Lines | Where-Object { $_.StartsWith('✖') })
    $unsure = @($Lines | Where-Object { $_.StartsWith('⚠') })
    if (-not $failed.Count -and -not $unsure.Count) {
        if (-not $Many) { $Many = Tr '✔ {0} ordinateurs' }
        $heading = if (-not $Outcome) { $Title } elseif ($Lines.Count -eq 1) { $Outcome[0] } else { $Outcome[-1] }
        Show-ActionNotice $heading $(if ($Lines.Count -eq 1) { $Lines[0] } else { $Many -f $Lines.Count }) ($Lines -join "`n")
        return
    }
    $sorted = $failed + $unsure + @($Lines | Where-Object { -not $_.StartsWith('✖') -and -not $_.StartsWith('⚠') })
    if (-not $failed.Count) {
        $heading = if ($unsure.Count -eq $Lines.Count) { (Tr '{0} : à vérifier') -f $Title } else { (Tr '{0} : {1} à vérifier sur {2}') -f $Title, $unsure.Count, $Lines.Count }
        Show-Dialog -Title $Title -Heading $heading -Icon 'warning' -Tone 'warn' -Content (New-ReportList $sorted) -MessageName (Format-ComputerList $sorted) -Owner $Owner
        return
    }
    $heading = if ($Lines.Count -eq 1) { (Tr '{0} : échec') -f $Title }
               elseif ($failed.Count -eq 1) { (Tr '{0} : 1 échec sur {1}') -f $Title, $Lines.Count }
               else { (Tr '{0} : {1} échecs sur {2}') -f $Title, $failed.Count, $Lines.Count }
    Show-Dialog -Title $Title -Heading $heading -Icon 'xcircle' -Tone 'danger' -Content (New-ReportList $sorted) -MessageName (Format-ComputerList $sorted) -Owner $Owner
}

$noticeTimer = [System.Windows.Threading.DispatcherTimer]::new()
$noticeTimer.Interval = [timespan]::FromSeconds(6)
$noticeTimer.Add_Tick({
    $script:noticeTimer.Stop()
    $script:toast.Visibility = 'Collapsed'
})
$toast.Add_MouseEnter({ $script:noticeTimer.Stop() })
$noticePersists = $false
# noticeReplaced: the kept toasts (gpupdate under way, Paramètres unreadable) that others covered, the last on top.
# noticeCount tells whether another was shown meanwhile (Show-KeptNoticeSince).
$noticeShown, $noticeIsCheck, $noticeIsRestored, $noticeCount = $null, $false, $false, 0
$noticeReplaced = [System.Collections.Generic.List[object]]::new()
$toast.Add_MouseLeave({ if (-not $script:noticePersists) { $script:noticeTimer.Start() } })
$root.FindName('toast_close').Add_Click({ Close-ActionNotice })

function Get-LastShownSelection($Grid) {
    # The lowest selected item whose row shows whole, or $null: what the notice bar must not hide as it makes the grid
    # shorter.
    if (-not $Grid -or -not $Grid.IsVisible -or $Grid.SelectedItems.Count -eq 0) { return $null }
    $last, $lowest = $null, -1.0
    foreach ($item in $Grid.SelectedItems) {
        $row = $Grid.ItemContainerGenerator.ContainerFromItem($item)
        if (-not $row -or -not $row.IsVisible) { continue }
        $top = $row.TranslatePoint([System.Windows.Point]::new(0, 0), $Grid).Y
        $bottom = $top + $row.ActualHeight
        if ($top -ge 0 -and $bottom -le $Grid.ActualHeight -and $bottom -gt $lowest) { $last, $lowest = $item, $bottom }
    }
    $last
}

function Set-NoticeState([string]$Title, [string]$Text, [string]$Details, [string]$Owner, [bool]$Check, [bool]$Persist) {
    # $Owner: the action the notice is of, its Title unless said. A kept toast of another action goes on the stack to
    # come back, unless a passing notice covers it. An action's own notice drops the copy of its kept toast: that's
    # over.
    if (-not $Owner) { $Owner = $Title }
    if (-not $Check) { Remove-ReplacedNotice $Owner }
    $shown = $script:noticeShown
    if ($script:noticePersists -and $shown -and -not $script:noticeIsCheck -and ($Check -or $Persist -or $script:noticeIsRestored) -and $shown.Owner -cne $Owner) {
        $script:noticeReplaced.Add($shown)
    }
    $script:noticeShown = @{ Title = $Title; Text = $Text; Details = $Details; Owner = $Owner }
    $script:noticeIsCheck, $script:noticeIsRestored = $Check, $false
    $script:noticeCount++
}

function Remove-ReplacedNotice([string]$Owner) {
    # What they said is over.
    for ($i = $script:noticeReplaced.Count - 1; $i -ge 0; $i--) {
        if ($script:noticeReplaced[$i].Owner -ceq $Owner) { $script:noticeReplaced.RemoveAt($i) }
    }
}

function Show-ActionNotice([string]$Title, [string]$Text, [string]$Details, [switch]$Persist, [string]$Owner, [switch]$Check, [switch]$Quiet) {
    # Text's ✔ or ✖ gives the color; Details go in the tooltip. Persist: it stays until Hide-ActionNotice or the next
    # notice, for what's still under way. Owner: see Set-NoticeState. Check: a check of Caractéristiques. Quiet: one
    # already read, which Narrator doesn't read again.
    Set-NoticeState $Title $Text $Details $Owner ([bool]$Check) ([bool]$Persist)
    $Text = ConvertTo-FrenchError $Text
    $Details = ConvertTo-FrenchError $Details
    $icon, $colors = if ($Text.StartsWith('✔')) { 'check', ('R.SuccessBg', 'R.SuccessText') }
                     elseif ($Text.StartsWith('✖')) { 'x', ('R.DangerBg', 'R.DangerText') }
                     else { 'info', ('R.Selection', 'R.AccentText') }
    # The window's own parts (script:): called from a dialog's OK, a name like $root could be the dialog's.
    $tile = $script:toastIcon
    $tile.SetResourceReference([System.Windows.Controls.Border]::BackgroundProperty, $colors[0])
    $tile.SetResourceReference([System.Windows.Documents.TextElement]::ForegroundProperty, $colors[1])
    $tile.Child = [System.Windows.Markup.XamlReader]::Parse((Get-IconXaml $icon 13).Replace('<Viewbox ', '<Viewbox xmlns="http://schemas.microsoft.com/winfx/2006/xaml/presentation" '))
    $script:toastTitle.Text = (Tr '{0} : {1}') -f $Title, ''
    $script:toastText.Text = $Text.TrimStart('✔', '✖').Trim()
    [System.Windows.Automation.AutomationProperties]::SetName($script:actionNotice, ((Tr '{0} : {1}') -f $Title, $Text))
    # Narrator reads it as it shows: at once for a failure, after what it's saying for the rest.
    $live = if ($Text.StartsWith('✖')) { 'Assertive' } else { 'Polite' }
    [System.Windows.Automation.AutomationProperties]::SetLiveSetting($script:actionNotice, $live)
    $toast = $script:toast
    # About 110 characters fit on a line in the narrowest window, at 130 % text.
    $toast.ToolTip = if ($Details -and $Details -ne $Text) { $Details } elseif ($Title.Length + $Text.Length -gt 200) { $Text }
    # The bar makes the page shorter: the last selected row that showed whole is brought back into view.
    $grid = if ($script:UserPage.Shown) { $script:UserPage.Root.FindName('user_grid') }
            elseif ($script:GroupPage.Shown) { $script:GroupPage.Root.FindName('group_grid') }
            elseif ($script:DhcpPage.Shown) { $script:DhcpPage.Root.FindName("$((Get-DhcpPageActive).Prefix)_grid") }
            else { $script:dataGrid }
    $keep = Get-LastShownSelection $grid
    $toast.Visibility = 'Visible'
    # Once shown: a collapsed text isn't in UI Automation, so its event would reach no one.
    $peer = [System.Windows.Automation.Peers.UIElementAutomationPeer]::CreatePeerForElement($script:actionNotice)
    if ($peer -and -not $Quiet) { $peer.RaiseAutomationEvent([System.Windows.Automation.Peers.AutomationEvents]::LiveRegionChanged) }
    if ($null -ne $keep) {
        $null = $script:win.Dispatcher.BeginInvoke([Action]{ $grid.ScrollIntoView($keep) }.GetNewClosure(), [System.Windows.Threading.DispatcherPriority]::Loaded)
    }
    $duration = [System.Windows.Duration]::new([timespan]::FromMilliseconds(180))
    $toast.BeginAnimation([System.Windows.UIElement]::OpacityProperty, [System.Windows.Media.Animation.DoubleAnimation]::new(0, 1, $duration))
    $slide = [System.Windows.Media.TranslateTransform]::new()
    $toast.RenderTransform = $slide
    $slide.BeginAnimation([System.Windows.Media.TranslateTransform]::YProperty, [System.Windows.Media.Animation.DoubleAnimation]::new(8, 0, $duration))
    $script:noticeTimer.Stop()
    # 6 seconds, a second more per 25 characters past 60, up to 15.
    $script:noticeTimer.Interval = [timespan]::FromSeconds([math]::Min(15, 6 + [math]::Max(0, ($Title.Length + $Text.Length - 60) / 25)))
    $script:noticePersists = [bool]$Persist
    if (-not $Persist) { $script:noticeTimer.Start() }
}

function Hide-ActionNotice([string]$Owner, [switch]$Check) {
    # Hides the toast that Persist kept, when it's $Owner's (or a check's, with -Check). What's still kept under it
    # comes back after the caller, whose own notice would otherwise cover it at once.
    if ($Owner) { Remove-ReplacedNotice $Owner }
    if (-not $script:noticePersists) { return }
    $mine = if ($Check) { $script:noticeIsCheck } else { -not $script:noticeIsCheck -and $Owner -and $script:noticeShown.Owner -ceq $Owner }
    if (-not $mine) { return }
    $script:noticePersists = $false
    $script:toast.Visibility = 'Collapsed'
    $null = $script:win.Dispatcher.BeginInvoke([System.Windows.Threading.DispatcherPriority]::Background, [Action[object]]{
        param($count)
        $null = Show-KeptNoticeSince $count
    }, $script:noticeCount)
}

function Show-KeptNoticeSince([int]$Count) {
    # Unless a notice was shown since $Count (noticeCount): its own tick brings back what's kept.
    if ($script:noticeCount -ne $Count -or -not (Get-Command Show-KeptNotice -ErrorAction Ignore)) { return $false }
    Show-KeptNotice
}

function Close-ActionNotice {
    # A kept toast is closed for good, with what's kept under it. A passing one is only over sooner: what's kept comes
    # back.
    $kept = $script:noticePersists
    $script:noticeTimer.Stop()
    $script:toast.Visibility = 'Collapsed'
    $script:noticePersists = $false
    if ($kept) {
        $script:noticeReplaced.Clear()
        $script:SpecsCheckNotices.Clear()
    }
    elseif (Get-Command Show-KeptNotice -ErrorAction Ignore) { $null = Show-KeptNotice }
}

function Restore-ReplacedNotice {
    # $false when there's none.
    if (-not $script:noticeReplaced.Count) { return $false }
    $replaced = $script:noticeReplaced[$script:noticeReplaced.Count - 1]
    $script:noticeReplaced.RemoveAt($script:noticeReplaced.Count - 1)
    Show-ActionNotice $replaced.Title $replaced.Text $replaced.Details -Owner $replaced.Owner -Persist -Quiet
    $script:noticeIsRestored = $true
    $true
}

. "$PSScriptRoot\ComputerActions.ps1"

# Once the window is idle: the actions then don't wait for it.
if (-not $useFakeAD) {
    $win.Add_ContentRendered({
        $null = $script:win.Dispatcher.BeginInvoke([Action]{
            try { Import-Module ActiveDirectory -Global -ErrorAction Stop }
            catch { Write-Host ((Tr 'Module ActiveDirectory non chargé : {0}') -f $_) }
        }, [System.Windows.Threading.DispatcherPriority]::ApplicationIdle)
    })
}

function Update-DomainBox($Box, [string[]]$Domains, [string]$Default) {
    # What the box showed stays chosen while it's still offered. What stays isn't taken out and put back, so the list
    # doesn't lose its choice.
    $wanted = @(Tr 'Tous les domaines') + @($Domains)
    $shown = [string]$Box.SelectedItem
    for ($i = $Box.Items.Count - 1; $i -ge 0; $i--) { if ($wanted -cnotcontains [string]$Box.Items[$i]) { $Box.Items.RemoveAt($i) } }
    for ($i = 0; $i -lt $wanted.Count; $i++) {
        if ($i -lt $Box.Items.Count -and [string]$Box.Items[$i] -ceq $wanted[$i]) { continue }
        $at = $Box.Items.IndexOf($wanted[$i])
        if ($at -ge 0) { $Box.Items.RemoveAt($at) }
        $Box.Items.Insert($i, $wanted[$i])
    }
    $choice = if ($shown -and $wanted -ccontains $shown) { $shown } else { $Default }
    if ([string]$Box.SelectedItem -cne $choice) { $Box.SelectedItem = $choice }
}

function Update-DomainList([string[]]$Domains) {
    # The forest's answer, come once the window shows. Going from one domain to several, or back, also shows or hides
    # the Domaine lists and column, and changes the window's minimum width; the columns' menu follows at the next start.
    # $false when it's the same list.
    $before = @($script:domainList)
    if (($before -join ',') -ceq (@($Domains) -join ',')) { return $false }
    $hadChoice = $script:showDomains
    $script:domainList = @($Domains)
    $script:defaultDomain = Get-DefaultDomain $Domains
    $script:showDomains = $Domains.Count -gt 1
    Update-DomainBox $script:comboBoxDomain $Domains $script:defaultDomain
    # The others read the list when they're made.
    foreach ($page in @($script:SearchPages.Values)) {
        $box = $page.Root.FindName("$($page.Prefix)_domain")
        Update-DomainBox $box $Domains $script:defaultDomain
        $box.Visibility = ConvertTo-Visibility $script:showDomains
    }
    if ($script:showDomains -ne $hadChoice) {
        # Taken out of its row when there was a single domain (ComputerPage.ps1).
        $panel = $script:root.FindName('scope_panel')
        if ($script:showDomains) { $panel.Children.Insert(0, $script:comboBoxDomain) }
        else { $panel.Children.Remove($script:comboBoxDomain) }
        Update-ColumnVisibility
        $width = Get-MainMinWidth $script:showDomains
        if ($script:BaseMinSize.ContainsKey($script:win)) {
            $script:BaseMinSize[$script:win].Width = $width
            Set-WindowMinSize $script:win
        }
        else { $script:win.MinWidth = $width }
    }
    # As $searchThreadCount gives them for this many domains.
    $null = $script:searchPool.SetMinRunspaces([Math]::Min([Math]::Max($Domains.Count, 2), 4))
    Write-Host ((Tr 'Domaines : {0}') -f ($Domains -join ', '))
    $added = @($Domains | Where-Object { $before -notcontains $_ })
    $removed = @($before | Where-Object { $Domains -notcontains $_ })
    $changes = @(
        if ($added.Count -gt 1) { (Tr '{0} ajoutés') -f ($added -join ', ') } elseif ($added.Count) { (Tr '{0} ajouté') -f $added[0] }
        if ($removed.Count -gt 1) { (Tr '{0} retirés') -f ($removed -join ', ') } elseif ($removed.Count) { (Tr '{0} retiré') -f $removed[0] }
    )
    if ($changes.Count) { Show-ActionNotice (Tr 'Domaines de la forêt') ($changes -join ' · ') }
    $true
}

function Watch-DomainLookup {
    # The forest's answer, when Repère started before it came. An error, or no answer in two minutes, is said in the
    # console only: the list Repère started on stays.
    $timer = [System.Windows.Threading.DispatcherTimer]::new()
    $timer.Interval = [timespan]::FromMilliseconds(250)
    $timer.Add_Tick({
        param($timer)
        $lookup = $script:DomainLookup
        # Already read by another watch.
        if (-not $lookup) { $timer.Stop(); return }
        $answer = Receive-DomainLookup $lookup
        if (-not $answer) {
            if ($lookup.Watch.Elapsed.TotalSeconds -lt 120) { return }
            $answer = @{ Error = (Tr 'pas de réponse en {0} secondes') -f 120 }
        }
        $timer.Stop()
        $script:DomainLookup = $null
        if (-not $answer.Contains('Domains')) {
            Write-Host ((Tr 'Domaines de la forêt non lus : {0}') -f $answer.Error)
            return
        }
        Save-DomainList $script:DomainSource $answer.Domains
        $null = Update-DomainList $answer.Domains
    })
    $timer.Start()
}

if ($script:DomainLookup) { $win.Add_ContentRendered({ if ($script:DomainLookup) { Watch-DomainLookup } }) }

# WinRM is put back where only Repère's windows used it, a few seconds at most. The DHCP reads are stopped, so that a
# server that hangs doesn't keep the process alive.
$win.Add_Closing({
    param($window, $e)
    if ($e.Cancel) { return }
    $script:Settings.Exiting = $true
    if ($script:Settings.Window) { $script:Settings.Window.Close() }
    Save-WindowSetting
    Clear-SecretClipboard -Closing
    Exit-WinRMLease
    Stop-DhcpBackgroundRead
})

# Closed from the taskbar while reduced, it opens again as it was shown.
$windowMaximized = [bool]$placement.Maximized
$win.Add_StateChanged({ if ($script:win.WindowState -ne 'Minimized') { $script:windowMaximized = $script:win.WindowState -eq 'Maximized' } })

function Save-WindowSetting {
    $bounds = if ($script:win.WindowState -eq 'Normal') { [System.Windows.Rect]::new($script:win.Left, $script:win.Top, $script:win.ActualWidth, $script:win.ActualHeight) } else { $script:win.RestoreBounds }
    $setting = [ordered]@{}
    if (-not $bounds.IsEmpty) { $setting.Width = [Math]::Round($bounds.Width); $setting.Height = [Math]::Round($bounds.Height) }
    $setting.Maximized = if ($script:win.WindowState -eq 'Minimized') { $script:windowMaximized } else { $script:win.WindowState -eq 'Maximized' }
    $setting.Page = if ($script:UserPage.Shown) { 'users' } elseif ($script:GroupPage.Shown) { 'groups' } elseif ($script:DhcpPage.Shown) { 'dhcp' } else { 'computers' }
    Save-JsonSetting $script:windowSettingPath $setting
}

# Asked at most once a day (GitHub limits how often an address may ask, and a team often shares one). A failure is
# silent: it's asked again at the next start. With the fake AD, only when the UI tests give the answer (Get-TestHook):
# on a real domain, that variable can't point the notice at a link of its own.
$updateCheckScript = {
    param([string]$Answer)
    if ($Answer) { return $Answer | ConvertFrom-Json }
    Invoke-RestMethod -Uri 'https://api.github.com/repos/reperedev/Repere/releases/latest' -Headers @{ 'User-Agent' = 'Repere' } -TimeoutSec 10 -ErrorAction Stop
}.ToString()
$releaseCheckPath = Get-SettingPath 'version.json'
$script:updateAnswer = Get-TestHook UPDATE_RELEASE
if (-not $NoUpdateCheck -and (-not $useFakeAD -or $script:updateAnswer)) {
    $lastCheck = if (-not $script:updateAnswer) { Read-ReleaseCheck $releaseCheckPath ([datetime]::UtcNow) }
    if ($lastCheck) { Update-ReleaseNotice (Get-NewerRelease $lastCheck $script:RepereVersion) }
    else {
        $win.Add_ContentRendered({
            Start-BackgroundAction $script:updateCheckScript @{ Answer = "$script:updateAnswer" } 20 {
                param($output, $failure)
                if ($failure) { Write-Verbose "New version not checked: $failure"; return }
                $release = @($output)[0]
                if (-not $script:updateAnswer) { Save-ReleaseCheck $script:releaseCheckPath $release ([datetime]::UtcNow) }
                Update-ReleaseNotice (Get-NewerRelease $release $script:RepereVersion)
            }
        })
    }
}

# A settings file that couldn't be read: this run has its defaults, and a toast that stays says so (#243). A save of
# parametres.json moves the file aside first (Save-JsonSetting).
if ($script:UnreadableSettings.Count) {
    $win.Add_ContentRendered({
        $names = @($script:UnreadableSettings.Keys) -join ', '
        $errors = @(foreach ($name in $script:UnreadableSettings.Keys) { "$name : $($script:UnreadableSettings[$name])" }) -join "`n"
        Show-ActionNotice (Tr 'Paramètres') ('✖ ' + ((Tr '{0} illisible, valeurs par défaut. Le fichier est gardé dans {1} pour être corrigé.') -f $names, $script:SettingsFolder)) $errors -Persist
    })
}

Start-Changelog

if ($windowSetting -and $windowSetting.Page -in 'users', 'groups', 'dhcp') {
    $win.Add_Loaded({ Show-Page $script:windowSetting.Page })
}

# For the UI tests' -Strict, which read the error output. An error inside an event handler only stops its statement:
# $Error still keeps it. Written every half second, as a test that fails may have Repère stopped, not closed.
if ($env:REPERE_STRICT) {
    $script:StrictErrorIds = 'PropertyNotFoundStrict', 'VariableIsUndefined', 'System.IndexOutOfRangeException', 'NullArrayIndex', 'InvokeMethodOnNull', 'NullArray',
                             'CommandNotFoundException'
    $script:StrictErrorsWritten = [System.Collections.Generic.HashSet[object]]::new()
    function Write-StrictError {
        foreach ($record in @($Error)) {
            if ($record -isnot [System.Management.Automation.ErrorRecord] -or -not $script:StrictErrorsWritten.Add($record)) { continue }
            if ($script:StrictErrorIds -contains $record.FullyQualifiedErrorId) {
                [Console]::Error.WriteLine("Strict: $($record.InvocationInfo.ScriptName):$($record.InvocationInfo.ScriptLineNumber) $($record.Exception.Message)")
            }
        }
    }
    $script:StrictErrorTimer = [System.Windows.Threading.DispatcherTimer]::new()
    $script:StrictErrorTimer.Interval = [timespan]::FromMilliseconds(500)
    $script:StrictErrorTimer.Add_Tick({ Write-StrictError })
    $script:StrictErrorTimer.Start()
}

# From here, the trap at the top does nothing.
$script:RepereStarting = $false
$null = $win.ShowDialog()

# Redémarrer Repère: everything is saved, so the new one starts only now. Never when the close was cancelled: ShowDialog
# hasn't returned then.
if ($script:RestartRequested) {
    try {
        $start = Get-RepereRestartStart (Get-Process -Id $PID).Path $PSCommandPath $PSBoundParameters
        $null = Start-Process -FilePath $start.FilePath -ArgumentList $start.Arguments -WindowStyle Hidden -ErrorAction Stop
    }
    catch { Exit-Repere ((Tr 'Repère n''a pas pu redémarrer : {0}. Relancez-le.') -f $_.Exception.Message) }
}

if ($env:REPERE_STRICT) { Write-StrictError }
