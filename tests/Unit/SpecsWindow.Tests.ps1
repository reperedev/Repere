# The Caractéristiques window (SpecsWindow.ps1), shown off the screen: what a reading's end draws again, Logiciels closed
# at first, its filter's delay, the XAML made once per language, and who closes the session the check gives. The readings
# run in their real runspace, on a collector of the tests' own that can wait, or on PCSpecs.ps1 and the fake AD.

BeforeAll {
    . (Join-Path $PSScriptRoot 'LoadRepere.ps1')
    Import-RepereFakeAD
    $script:FakeADFile = Join-Path $script:RepereSource 'FakeAD\FakeAD.psm1'

    $app = [System.Windows.Application]::Current
    if (-not $app) { $app = [System.Windows.Application]::new() }
    $app.ShutdownMode = [System.Windows.ShutdownMode]::OnExplicitShutdown
    if (-not $app.Resources.Contains('Field')) { $app.Resources = [System.Windows.Markup.XamlReader]::Parse($script:SharedResources) }

    if (-not ('RepereTestSession' -as [type])) {
        # Stands for a CimSession: how many times it was closed.
        Add-Type -TypeDefinition 'public class RepereTestSession : System.IDisposable { public int Closed; public void Dispose() { System.Threading.Interlocked.Increment(ref Closed); } }'
    }

    # Called on each window before it's shown: off the screen, without the focus.
    function Set-WindowChrome { }
    function Set-WindowInWorkArea($Window) { }
    function Register-OwnerFocus($Window) {
        $Window.WindowStartupLocation = [System.Windows.WindowStartupLocation]::Manual
        $Window.Left = -20000
        $Window.Top = -20000
        $Window.ShowActivated = $false
        $Window.ShowInTaskbar = $false
        $Window.Resources['R.DangerText'] = [System.Windows.Media.Brushes]::Red
        $Window.Resources['R.WarnText'] = [System.Windows.Media.Brushes]::Orange
    }
    function ConvertTo-Visibility([bool]$Visible) { if ($Visible) { [System.Windows.Visibility]::Visible } else { [System.Windows.Visibility]::Collapsed } }

    # The sections drawn, in order, as « Name » or « Name+ » with alerts to color.
    $script:Drawn = [System.Collections.Generic.List[string]]::new()
    $script:RealSetSection = ${function:Set-SpecsSection}
    function Set-SpecsSection($State, [string]$Key, $Data, $Alerts) {
        $script:Drawn.Add("$Key$(if (@($Alerts | Where-Object { $_ }).Count) { '+' })")
        & $script:RealSetSection $State $Key $Data $Alerts
    }

    # The tests' collector: a real reading's sections, made again in its runspace. It waits for Gate before its end.
    $script:RealCollector = $script:SpecsCollectorPath
    $script:Sample = Get-PCSpec 'ord-01.demo.local'
    $script:TestCollector = Join-Path $TestDrive 'Collector.ps1'
    Set-Content -LiteralPath $script:TestCollector -Encoding utf8BOM -Value @'
function Get-PCSpec {
    param($ComputerName, $SectionQueue, $Protocol, $Connection)
    $test = [System.AppDomain]::CurrentDomain.GetData('Repere.SpecsTest')
    $test.Calls.Add(@{ Protocol = $Protocol; Connection = $Connection })
    $result = $test.Sample.PSObject.Copy()
    $SectionQueue.Enqueue([pscustomobject]@{ Name = 'Connexion'; Data = $null; Error = $null })
    foreach ($name in $test.Sections) {
        $result.$name = & { if ($name -ne $test.Failed) { $test.Sample.$name.PSObject.Copy() } }
        $SectionQueue.Enqueue([pscustomobject]@{ Name = $name; Data = $result.$name; Error = $null })
    }
    while (-not $test.Gate.IsSet) { Start-Sleep -Milliseconds 20 }
    $result.Alerts = @($test.Alerts)
    [pscustomobject]$result
}
'@

    function Wait-Window([scriptblock]$Until, [int]$Milliseconds = 15000) {
        # The window's timers run meanwhile. Returns whether $Until came true; without it, waits the whole time.
        $watch = [System.Diagnostics.Stopwatch]::StartNew()
        while ($watch.ElapsedMilliseconds -lt $Milliseconds) {
            [System.Windows.Threading.Dispatcher]::CurrentDispatcher.Invoke([Action]{}, [System.Windows.Threading.DispatcherPriority]::ApplicationIdle)
            if ($Until -and (& $Until)) { return $true }
            [System.Threading.Thread]::Sleep(5)
        }
        $false
    }
    function New-TestComputer([string]$Name = 'ORD-01') {
        [pscustomobject]@{ ComputerName = $Name; HostName = "$($Name.ToLowerInvariant()).demo.local"; Domain = 'demo.local'; DistinguishedName = "CN=$Name,DC=demo,DC=local"; Description = '' }
    }
    function New-TestConnection { @{ Session = [RepereTestSession]::new(); Protocol = 'DCOM'; System = $null } }
    function Open-TestWindow([hashtable]$Connection, [string]$Name = 'ORD-01', [string]$FakeModule) {
        Show-SpecsWindow (New-TestComputer $Name) $null $null $FakeModule -Connection $Connection
        $script:SpecsWindows["demo.local|CN=$Name,DC=demo,DC=local"].Tag
    }
    function Wait-Reading($State) { (Wait-Window { -not $State.Job }) | Should -BeTrue }
    function Get-RowCount($Element) {
        if ($Element -is [System.Windows.Controls.DataGridRow]) { return 1 }
        $count = 0
        for ($i = 0; $i -lt [System.Windows.Media.VisualTreeHelper]::GetChildrenCount($Element); $i++) { $count += Get-RowCount ([System.Windows.Media.VisualTreeHelper]::GetChild($Element, $i)) }
        $count
    }
    function Invoke-Click($Button) { $Button.RaiseEvent([System.Windows.RoutedEventArgs]::new([System.Windows.Controls.Primitives.ButtonBase]::ClickEvent)) }
    function Initialize-SpecsTest {
        $script:SpecsCollectorPath = $script:TestCollector
        $script:Test = @{
            Sample = $script:Sample; Sections = @($script:SpecsSections.Keys); Failed = ''; Calls = [System.Collections.Generic.List[object]]::new()
            Gate = [System.Threading.ManualResetEventSlim]::new($true); Alerts = @()
        }
        [System.AppDomain]::CurrentDomain.SetData('Repere.SpecsTest', $script:Test)
        $script:Drawn.Clear()
    }
    function Clear-SpecsTest {
        $script:Test.Gate.Set()
        foreach ($window in @($script:SpecsWindows.Values)) { $window.Close() }
    }
}

AfterAll {
    [System.AppDomain]::CurrentDomain.SetData('Repere.SpecsTest', $null)
    [System.AppDomain]::CurrentDomain.SetData('Repere.TextTable', $null)
}

Describe 'A reading''s end' {
    BeforeEach { Initialize-SpecsTest }
    AfterEach { Clear-SpecsTest }

    It 'Draws again only the section with an alert, and colors it' {
        $script:Test.Gate.Reset()
        $script:Test.Alerts = @([pscustomobject]@{ Section = 'General'; Field = 'LastBoot'; Level = 'warn'; Message = 'Redémarrer' })
        $state = Open-TestWindow
        (Wait-Window { $script:Drawn.Count -eq 9 }) | Should -BeTrue
        $disk = $state.Controls['disk_panel'].Children[0]
        $script:Test.Gate.Set()
        Wait-Reading $state

        @($script:Drawn | Select-Object -Skip 9) | Should -Be @('General+')
        [object]::ReferenceEquals($state.Controls['disk_panel'].Children[0], $disk) | Should -BeTrue
        $state.Controls['spec_General_LastBoot'].Foreground | Should -Be ([System.Windows.Media.Brushes]::Orange)
        $state.Summaries['General'] | Should -BeLike '⚠ *'
        $state.Summaries['Disk'] | Should -Not -BeLike '⚠ *'
        $state.Last | Should -Not -BeNullOrEmpty
    }

    It 'Leaves a section that failed as it is' {
        $script:Test.Failed = 'Memory'
        $state = Open-TestWindow
        Wait-Reading $state
        $script:Drawn | Should -HaveCount 9
        $state.Controls['spec_Memory_Total'].Text | Should -BeExactly '—'
        $state.Summaries['Memory'] | Should -BeExactly 'Non lue'
    }

    It 'Takes the colors away when the next reading has no alert' {
        $script:Test.Alerts = @([pscustomobject]@{ Section = 'General'; Field = 'LastBoot'; Level = 'warn'; Message = 'Redémarrer' })
        $state = Open-TestWindow
        Wait-Reading $state
        $script:Test.Alerts = @()
        Start-SpecsReading $state
        Wait-Reading $state
        $state.Controls['spec_General_LastBoot'].Foreground | Should -Not -Be ([System.Windows.Media.Brushes]::Orange)
        $state.Summaries['General'] | Should -Not -BeLike '⚠ *'
    }

    It 'Shows the whole previous reading when the next one is cancelled' {
        $state = Open-TestWindow
        Wait-Reading $state
        $script:Test.Gate.Reset()
        $script:Test.Sections = @('General', 'Network')
        $script:Drawn.Clear()
        Start-SpecsReading $state
        (Wait-Window { $script:Drawn.Count -eq 2 }) | Should -BeTrue
        $state.Controls['spec_Processor_Name'].Text | Should -BeExactly '…'
        $script:Drawn.Clear()
        Stop-SpecsReading $state

        $script:Drawn | Should -HaveCount 9
        @($state.Values | Where-Object Text -eq '…') | Should -BeNullOrEmpty
        $state.Controls['disk_panel'].Children.Count | Should -BeGreaterThan 0
        $state.Controls['software_count'].Text | Should -BeExactly '7 logiciels'
        $state.Controls['spec_status'].Text | Should -BeLike 'Lecture annulée*'
    }

    It 'Is the same with the real collector: only the sections with alerts are drawn twice' {
        $script:SpecsCollectorPath = $script:RealCollector
        $state = Open-TestWindow -FakeModule $script:FakeADFile
        Wait-Reading $state
        $state.Last | Should -Not -BeNullOrEmpty -Because $state.Controls['spec_error_text'].Text
        $sections = @($state.Last.Alerts | ForEach-Object Section | Select-Object -Unique)
        $sections.Count | Should -BeGreaterThan 0
        @($script:Drawn | Select-Object -First 9) | Should -Not -BeLike '*+'
        @($script:Drawn | Select-Object -Skip 9 | Sort-Object) | Should -Be @($sections | ForEach-Object { "$_+" } | Sort-Object)
    }
}

Describe 'Logiciels' {
    BeforeEach { Initialize-SpecsTest }
    AfterEach { Clear-SpecsTest }

    It 'Is not laid out while closed, and shows its rows once opened' {
        $state = Open-TestWindow
        $state.Controls['body_Software'].Visibility | Should -Be 'Collapsed'
        Wait-Reading $state
        $null = Wait-Window -Milliseconds 100
        Get-RowCount $state.Controls['software_grid'] | Should -Be 0
        $state.Controls['summary_Software'].Text | Should -BeExactly '7 logiciels'
        Invoke-Click $state.Controls['toggle_Software']
        $null = Wait-Window -Milliseconds 100
        Get-RowCount $state.Controls['software_grid'] | Should -Be 7
    }

    It 'Follows the window''s height, and its whole section stays in view' {
        $script:Test.Sample = $script:Sample.PSObject.Copy()
        $script:Test.Sample.Software = [pscustomobject]@{ Count = 100; Programs = @(1..100 | ForEach-Object { [pscustomobject]@{ Name = "Programme $_"; Version = '1'; Publisher = ''; InstallDate = $null; InstallDateText = ''; Scope = '' } }) }
        $state = Open-TestWindow
        Wait-Reading $state
        Invoke-Click $state.Controls['toggle_Software']
        $grid, $card, $page = 'software_grid', 'card_Software', 'spec_scroll' | ForEach-Object { $state.Controls[$_] }
        # No higher than the screen of GitHub's machines (768).
        $state.Window.Height = 620
        $null = Wait-Window -Milliseconds 100
        $small = $grid.ActualHeight
        $small | Should -BeGreaterThan 320
        $card.ActualHeight | Should -BeLessOrEqual $page.ActualHeight
        $state.Window.Height = 700
        $null = Wait-Window -Milliseconds 100
        $grid.ActualHeight | Should -Be ($small + 80)
        $card.ActualHeight | Should -BeLessOrEqual $page.ActualHeight
        # A small window: as high as it always was, and the page scrolls.
        $state.Window.Height = 420
        $null = Wait-Window -Milliseconds 100
        $grid.ActualHeight | Should -Be 320
        # Filtered, it doesn't move.
        $state.Window.Height = 620
        $state.Controls['software_filter'].Text = 'Programme 55'
        (Wait-Window { $state.Controls['software_count'].Text -eq '1 sur 100' }) | Should -BeTrue
        $grid.ActualHeight | Should -Be $small
    }

    It 'Is no higher than its programs: <Count>' -ForEach @(@{ Count = 2; Height = 320 }, @{ Count = 12; Height = 400 }) {
        $script:Test.Sample = $script:Sample.PSObject.Copy()
        $script:Test.Sample.Software = [pscustomobject]@{ Count = $Count; Programs = @(1..$Count | ForEach-Object { [pscustomobject]@{ Name = "Programme $_"; Version = '1'; Publisher = ''; InstallDate = $null; InstallDateText = ''; Scope = '' } }) }
        $state = Open-TestWindow
        Wait-Reading $state
        Invoke-Click $state.Controls['toggle_Software']
        $null = Wait-Window -Milliseconds 100
        $state.Controls['software_grid'].ActualHeight | Should -Be $Height
        # Every program shows without scrolling.
        $state.Controls['software_grid'].Template.FindName('DG_ScrollViewer', $state.Controls['software_grid']).ScrollableHeight | Should -Be 0
    }

    It 'Leaves the wheel to the page at its end only' {
        $script:Test.Sample = $script:Sample.PSObject.Copy()
        $script:Test.Sample.Software = [pscustomobject]@{ Count = 100; Programs = @(1..100 | ForEach-Object { [pscustomobject]@{ Name = "Programme $_"; Version = '1'; Publisher = ''; InstallDate = $null; InstallDateText = ''; Scope = '' } }) }
        $state = Open-TestWindow
        Wait-Reading $state
        Invoke-Click $state.Controls['toggle_Software']
        $null = Wait-Window -Milliseconds 150
        $grid, $page = $state.Controls['software_grid'], $state.Controls['spec_scroll']
        $list = $grid.Template.FindName('DG_ScrollViewer', $grid)
        $turn = {
            param([int]$Delta)
            $e = [System.Windows.Input.MouseWheelEventArgs]::new([System.Windows.Input.Mouse]::PrimaryDevice, 0, $Delta)
            $e.RoutedEvent = [System.Windows.UIElement]::PreviewMouseWheelEvent
            $grid.RaiseEvent($e)
            $null = Wait-Window -Milliseconds 50
            $e.Handled
        }
        $page.ScrollToBottom()
        $null = Wait-Window -Milliseconds 50
        $before = $page.VerticalOffset
        $before | Should -BeGreaterThan 0
        # At the top, down is the list's own.
        & $turn -120 | Should -BeFalse
        $page.VerticalOffset | Should -Be $before
        & $turn 120 | Should -BeTrue
        $page.VerticalOffset | Should -BeLessThan $before
        $list.ScrollToBottom()
        $null = Wait-Window -Milliseconds 50
        & $turn 120 | Should -BeFalse
        & $turn -120 | Should -BeTrue
        $page.VerticalOffset | Should -Be $before
    }

    It 'Is the only section closed in the XAML, as in the window''s state' {
        $state = Open-TestWindow
        $root = [System.Windows.Markup.XamlReader]::Parse((Get-SpecsFinishedXaml))
        foreach ($key in $script:SpecsSections.Keys) {
            ($root.FindName("body_$key").Visibility -eq 'Visible') | Should -Be $state.Expanded[$key] -Because $key
        }
    }
}

Describe 'Logiciels'' filter' {
    BeforeEach {
        Initialize-SpecsTest
        $script:State = Open-TestWindow
        Wait-Reading $script:State
        $script:Refreshed = 0
        ([System.Collections.Specialized.INotifyCollectionChanged]$script:State.Software).add_CollectionChanged({ $script:Refreshed++ })
        $script:Box = $script:State.Controls['software_filter']
        $script:Count = $script:State.Controls['software_count']
    }
    AfterEach { Clear-SpecsTest }

    It 'Applies once, when the typing pauses' {
        foreach ($text in 'G', 'GO', 'GOOGLE') { $script:Box.Text = $text }
        $script:Count.Text | Should -BeExactly '7 logiciels'
        (Wait-Window { $script:Count.Text -eq '1 sur 7' } 3000) | Should -BeTrue
        $null = Wait-Window -Milliseconds 300
        $script:Refreshed | Should -Be 1
        @($script:State.Software)[0].Name | Should -BeExactly 'Google Chrome'
        $script:Box.Text = ''
        (Wait-Window { $script:Count.Text -eq '7 logiciels' } 3000) | Should -BeTrue
    }

    It 'Does nothing when only spaces or the case change' {
        $script:Box.Text = 'google'
        (Wait-Window { $script:Count.Text -eq '1 sur 7' } 3000) | Should -BeTrue
        $script:Refreshed = 0
        $script:Box.Text = ' GOOGLE '
        $script:State.FilterTimer.IsEnabled | Should -BeFalse
        $script:Box.Text = 'zoom'
        $script:Box.Text = 'google'
        $null = Wait-Window -Milliseconds 300
        $script:Refreshed | Should -Be 0
    }

    It 'Does nothing once the window is closed' {
        $script:Box.Text = 'google'
        $script:State.Window.Close()
        $script:State.FilterTimer.IsEnabled | Should -BeFalse
        Update-SpecsSoftwareFilter $script:State
        $null = Wait-Window -Milliseconds 300
        $script:Refreshed | Should -Be 0
        $script:State.SoftwareFilter | Should -BeExactly ''
    }

    It 'Shows the right programs when a reading ends before the delay does' {
        $script:Box.Text = 'google'
        Show-SpecsSoftware $script:State $script:State.Last.Software
        $script:Count.Text | Should -BeExactly '1 sur 7'
        $script:State.FilterTimer.IsEnabled | Should -BeFalse
    }

    It 'Keeps « … » when typing before the programs are read' {
        $script:Test.Gate.Reset()
        $script:Test.Sections = @('General')
        Start-SpecsReading $script:State
        $script:Box.Text = 'google'
        $null = Wait-Window -Milliseconds 400
        $script:Count.Text | Should -BeExactly '…'
    }
}

Describe 'Get-SpecsFinishedXaml' {
    BeforeEach { Initialize-SpecsTest }
    AfterEach { Clear-SpecsTest }

    It 'Is made once, and again in the language the file is loaded in' {
        Mock Expand-Icon { "made in $(Tr 'Copier')" }
        $script:SpecsFinishedXaml = $null
        Get-SpecsFinishedXaml | Should -BeExactly 'made in Copier'
        $null = Get-SpecsFinishedXaml
        Should -Invoke Expand-Icon -Times 1 -Exactly
        $script:SpecsFinishedXaml = $null
    }

    It 'Is in English once the file is loaded in English' {
        Get-SpecsFinishedXaml | Should -BeLike '*Text="Actualiser"*'
        try {
            [System.AppDomain]::CurrentDomain.SetData('Repere.TextTable', (Read-TextTable (Join-Path $script:RepereSource 'Language.en.psd1')))
            . (Join-Path $script:RepereSource 'SpecsWindow.ps1')
            $english = Get-SpecsFinishedXaml
            $english | Should -Not -BeLike '*Actualiser*'
            $english | Should -BeLike "*Text=`"$(Tr 'Actualiser')`"*"
        }
        finally {
            [System.AppDomain]::CurrentDomain.SetData('Repere.TextTable', $null)
            . (Join-Path $script:RepereSource 'SpecsWindow.ps1')
        }
        Get-SpecsFinishedXaml | Should -BeLike '*Text="Actualiser"*'
    }
}

Describe 'The check''s session' {
    BeforeEach { Initialize-SpecsTest }
    AfterEach { Clear-SpecsTest }

    It 'Goes to the first reading only' {
        $connection = New-TestConnection
        $state = Open-TestWindow $connection
        Wait-Reading $state
        Start-SpecsReading $state
        Wait-Reading $state
        $script:Test.Calls | Should -HaveCount 2
        [object]::ReferenceEquals($script:Test.Calls[0].Connection, $connection) | Should -BeTrue
        $script:Test.Calls[1].Connection | Should -BeNullOrEmpty
        $connection.Session.Closed | Should -Be 1
    }

    It 'Is closed when the window is already open' {
        $script:Test.Gate.Reset()
        $first = New-TestConnection
        $null = Open-TestWindow $first
        (Wait-Window { $script:Test.Calls.Count }) | Should -BeTrue
        Mock Show-OpenSpecsWindow { $true }
        $second = New-TestConnection
        Show-SpecsWindow (New-TestComputer) $null $null '' -Connection $second
        (Wait-Window { $second.Session.Closed }) | Should -BeTrue
        $first.Session.Closed | Should -Be 0
    }

    It 'Is closed when SCCM is read instead: <Way>' -ForEach @(@{ Way = 'answer already read' }, @{ Way = 'read now' }) {
        Mock Complete-SpecsSccmReading { }
        Mock Start-SpecsSccmReading { }
        $connection = New-TestConnection
        $more = if ($Way -eq 'read now') { @{ FromSccm = $true } } else { @{ SccmRead = @{ Answer = 'NotFound' } } }
        Show-SpecsWindow (New-TestComputer) $null $null '' -Connection $connection @more
        (Wait-Window { $connection.Session.Closed }) | Should -BeTrue
        $script:Test.Calls | Should -HaveCount 0
    }

    It 'Is closed when the window can''t be made' {
        Mock Get-SpecsFinishedXaml { throw 'no window' }
        $connection = New-TestConnection
        { Show-SpecsWindow (New-TestComputer) $null $null '' -Connection $connection } | Should -Throw 'no window'
        (Wait-Window { $connection.Session.Closed }) | Should -BeTrue
    }

    It 'Is closed when the reading is cancelled at once' {
        $connection = New-TestConnection
        $state = Open-TestWindow $connection
        Stop-SpecsReading $state
        (Wait-Window { $connection.Session.Closed }) | Should -BeTrue
    }

    It 'Is closed when the reading is cancelled halfway' {
        $script:Test.Gate.Reset()
        $connection = New-TestConnection
        $state = Open-TestWindow $connection
        (Wait-Window { $script:Test.Calls.Count }) | Should -BeTrue
        Stop-SpecsReading $state
        (Wait-Window { $connection.Session.Closed }) | Should -BeTrue
    }

    It 'Is closed when the collector doesn''t load' {
        $script:SpecsCollectorPath = Join-Path $TestDrive 'missing.ps1'
        $connection = New-TestConnection
        $state = Open-TestWindow $connection
        Wait-Reading $state
        $connection.Session.Closed | Should -BeGreaterThan 0
    }

    It 'Closes a real session, of this computer' {
        $session = [Microsoft.Management.Infrastructure.CimSession]::Create($null)
        $isClosed = { try { $session.QueryInstances('root\cimv2', 'WQL', 'SELECT Name FROM Win32_ComputerSystem') | Out-Null; $false } catch [System.ObjectDisposedException] { $true } }
        & $isClosed | Should -BeFalse
        Close-SpecsConnection @{ Session = $session; Protocol = 'WinRM'; System = $null }
        (Wait-Window $isClosed) | Should -BeTrue
    }

    It 'Accepts a sample session, which has nothing to close, and no session' {
        { Close-SpecsConnection @{ Session = [pscustomobject]@{ FakeHost = 'ord-01' }; Protocol = 'WinRM' } } | Should -Not -Throw
        { Close-SpecsConnection $null } | Should -Not -Throw
    }
}
