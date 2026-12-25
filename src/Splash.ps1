# The splash, shown as soon as PowerShell has loaded WPF: the main window takes seconds more, up to fifteen the first
# time after Windows starts, and someone who sees nothing starts a second Repère.
#
# On a thread of its own: the main window's is busy until that window shows, and Windows would show a splash on it as
# not responding. Its runspace has no commands, only .NET, and nothing crosses between the two threads but $State, a
# synchronized hashtable. It never stops Repère.
#
# A bare HwndSource, not a Window: Repère's handlers for every Window (Theme.ps1, Register-UiText) would run for a
# Window of this thread too, on the main runspace, where its objects can't be touched. It never takes the focus.

$script:Splash = $null

# $Title isn't the main window's, which the UI tests find it by.
$script:SplashScript = {
    param($State, [string]$Name, [string]$Title, [string]$AppearancePath, [string]$LogoPath)
    try {
        # Unhandled, an error on this thread would stop Repère.
        $dispatcher = [System.Windows.Threading.Dispatcher]::CurrentDispatcher
        $dispatcher.add_UnhandledException({
            param($splashDispatcher, $failure)
            $failure.Handled = $true
            $State.Error = "$($failure.Exception)"
            $null = $splashDispatcher.BeginInvokeShutdown('Normal')
        })

        # Defined with Reflection.Emit, as in Taskbar.ps1. Points go as arrays of two ints, rectangles of four and
        # MONITORINFO of ten, rather than as structures this assembly would have to define.
        $assembly = [System.Reflection.Emit.AssemblyBuilder]::DefineDynamicAssembly([System.Reflection.AssemblyName]::new('RepereSplash'), 'Run')
        $nativeType = $assembly.DefineDynamicModule('RepereSplash').DefineType('RepereSplash.Native', 'Public, Class, Abstract, Sealed')
        foreach ($call in @(@('user32.dll', 'GetCursorPos', [int], @(, [int[]])),
                            @('user32.dll', 'MonitorFromRect', [IntPtr], @([int[]], [uint32])),
                            @('user32.dll', 'GetMonitorInfo', [int], @([IntPtr], [int[]])),
                            @('user32.dll', 'SetWindowPos', [int], @([IntPtr], [IntPtr], [int], [int], [int], [int], [uint32])),
                            @('user32.dll', 'ReleaseCapture', [int], [type[]]::new(0)),
                            @('user32.dll', 'SendMessage', [int], @([IntPtr], [int], [IntPtr], [IntPtr])),
                            @('user32.dll', 'AllowSetForegroundWindow', [int], @(, [int])),
                            @('user32.dll', 'SetForegroundWindow', [int], @(, [IntPtr])),
                            @('dwmapi.dll', 'DwmSetWindowAttribute', [int], @([IntPtr], [int], [int].MakeByRefType(), [int])))) {
            $method = $nativeType.DefinePInvokeMethod($call[1], $call[0], 'Public, Static, PinvokeImpl', 'Standard', $call[2], [type[]]$call[3], 'Winapi', 'Unicode')
            $method.SetImplementationFlags('PreserveSig')
        }
        $native = $nativeType.CreateType()
        # In pixels. The main window opens on that screen too (Get-RepereLaunchCursor).
        $cursor = [int[]]::new(2)
        if ($native::GetCursorPos($cursor) -ne 0) { $State.Cursor = $cursor }

        # Light or dark, as the main window will be. Read with a regex: this runspace has no ConvertFrom-Json.
        $saved = try { [System.IO.File]::ReadAllText($AppearancePath) } catch { '' }
        $dark = if ($saved -match '"Theme"\s*:\s*"(Clair|Sombre)"') { $Matches[1] -eq 'Sombre' }
                else { [Microsoft.Win32.Registry]::GetValue('HKEY_CURRENT_USER\Software\Microsoft\Windows\CurrentVersion\Themes\Personalize', 'AppsUseLightTheme', 1) -eq 0 }
        # Theme.ps1's RepereLight and RepereDark palettes and accents, whatever theme the main window has.
        $brush = { param([int]$Rgb) $value = [System.Windows.Media.SolidColorBrush]::new([System.Windows.Media.Color]::FromRgb($Rgb -shr 16, ($Rgb -shr 8) -band 255, $Rgb -band 255)); $value.Freeze(); $value }
        $colors = if ([System.Windows.SystemParameters]::HighContrast) {
            @{ Surface = [System.Windows.SystemColors]::WindowBrush; Border = [System.Windows.SystemColors]::WindowTextBrush; Text = [System.Windows.SystemColors]::WindowTextBrush
               Track = [System.Windows.SystemColors]::GrayTextBrush; Accent = [System.Windows.SystemColors]::HighlightBrush }
        }
        elseif ($dark) { @{ Surface = & $brush 0x241E2C; Border = & $brush 0x3B3247; Text = & $brush 0xEEEAF3; Track = & $brush 0x3B3247; Accent = & $brush 0x7553FF } }
        else { @{ Surface = & $brush 0xFFFFFF; Border = & $brush 0xDED7E8; Text = & $brush 0x241D2D; Track = & $brush 0xEAE5F0; Accent = & $brush 0x6A48F2 } }

        # An empty style of its own for each: none of the application's (the main thread's) is looked up from this
        # thread.
        $element = { param([type]$Type) $value = $Type::new(); $value.Style = [System.Windows.Style]::new($Type); $value }
        # Three times its size, sharp up to 300 % scaling, rather than whole (1024 pixels).
        $logo = & $element ([System.Windows.Controls.Image])
        $logo.Width = 64
        $logo.Height = 64
        [System.Windows.Media.RenderOptions]::SetBitmapScalingMode($logo, 'HighQuality')
        $image = [System.Windows.Media.Imaging.BitmapImage]::new()
        $image.BeginInit()
        $image.UriSource = [Uri]$LogoPath
        $image.DecodePixelWidth = 192
        # Read whole as it loads: otherwise WPF keeps the file open, and an update can't replace it.
        $image.CacheOption = 'OnLoad'
        $image.EndInit()
        $image.Freeze()
        $logo.Source = $image
        $label = & $element ([System.Windows.Controls.TextBlock])
        $label.Text = $Name
        $label.FontFamily = [System.Windows.Media.FontFamily]::new('Segoe UI')
        $label.FontSize = 20
        $label.FontWeight = [System.Windows.FontWeights]::SemiBold
        $label.Foreground = $colors.Text
        $label.HorizontalAlignment = 'Center'
        $label.Margin = [System.Windows.Thickness]::new(0, 10, 0, 0)
        # 30 frames a second, half WPF's usual, leave the processor to the main window.
        $track = & $element ([System.Windows.Controls.Border])
        $track.Width = 120
        $track.Height = 4
        $track.Background = $colors.Track
        $track.Clip = [System.Windows.Media.RectangleGeometry]::new([System.Windows.Rect]::new(0, 0, 120, 4), 2, 2)
        $track.Margin = [System.Windows.Thickness]::new(0, 18, 0, 0)
        $bar = & $element ([System.Windows.Controls.Border])
        $bar.Width = 40
        $bar.CornerRadius = [System.Windows.CornerRadius]::new(2)
        $bar.Background = $colors.Accent
        $bar.HorizontalAlignment = 'Left'
        $shift = [System.Windows.Media.TranslateTransform]::new(-40, 0)
        $bar.RenderTransform = $shift
        $track.Child = $bar
        $move = [System.Windows.Media.Animation.DoubleAnimation]::new(-40, 120, [System.Windows.Duration]::new([timespan]::FromMilliseconds(1300)))
        $move.RepeatBehavior = [System.Windows.Media.Animation.RepeatBehavior]::Forever
        $move.EasingFunction = [System.Windows.Media.Animation.SineEase]@{ EasingMode = 'EaseInOut' }
        [System.Windows.Media.Animation.Timeline]::SetDesiredFrameRate($move, 30)
        # Still when Windows's animations are turned off.
        if ([System.Windows.SystemParameters]::ClientAreaAnimation) { $shift.BeginAnimation([System.Windows.Media.TranslateTransform]::XProperty, $move) }
        else { $shift.X = 40 }
        $panel = & $element ([System.Windows.Controls.StackPanel])
        $panel.HorizontalAlignment = 'Center'
        $panel.VerticalAlignment = 'Center'
        foreach ($child in $logo, $label, $track) { $null = $panel.Children.Add($child) }
        $card = & $element ([System.Windows.Controls.Border])
        $card.Background = $colors.Surface
        $card.BorderBrush = $colors.Border
        $card.BorderThickness = [System.Windows.Thickness]::new(1)
        $card.Cursor = [System.Windows.Input.Cursors]::AppStarting
        $card.Child = $panel
        # Dragged as by a title bar (WM_NCLBUTTONDOWN on HTCAPTION), still without taking the focus.
        $card.add_MouseLeftButtonDown({
            param($sender, $press)
            $press.Handled = $true
            $null = $native::ReleaseCapture()
            # Returns once it's let go.
            $null = $native::SendMessage($source.Handle, 0x00A1, [IntPtr]2, [IntPtr]::Zero)
            # The press went to this thread, not the main window's: Windows now lets only this thread bring a window in
            # front, and the main window would open behind the others. It hands that on to Repère, or does it itself
            # once the main window is shown. Moved first: whichever thread is last sees the other's part.
            $null = $native::AllowSetForegroundWindow([Environment]::ProcessId)
            $State.Moved = $true
            if ($State.MainWindow -ne [IntPtr]::Zero) { $null = $native::SetForegroundWindow($State.MainWindow) }
        })

        # WS_POPUP; WS_EX_NOACTIVATE and WS_EX_TOOLWINDOW (no taskbar button); CS_DROPSHADOW.
        $parameters = [System.Windows.Interop.HwndSourceParameters]::new($Title)
        $parameters.WindowStyle = 0x80000000
        $parameters.ExtendedWindowStyle = 0x08000080
        $parameters.WindowClassStyle = 0x00020000
        $source = [System.Windows.Interop.HwndSource]::new($parameters)
        # Otherwise, given no size, it would take its content's.
        $source.SizeToContent = 'Manual'
        $source.RootVisual = $card
        # In WPF's units, centered on the work area of the screen under the mouse pointer.
        $width = 280
        $height = 184
        # Repère is aware of the system's DPI, not of each screen's, and Windows gives it every screen's rectangle at
        # that scale: one scale converts both ways.
        $scale = $source.CompositionTarget.TransformToDevice
        $area = [System.Windows.SystemParameters]::WorkArea
        if ($State.Cursor) {
            $monitor = $native::MonitorFromRect([int[]]@($cursor[0], $cursor[1], ($cursor[0] + 1), ($cursor[1] + 1)), 2)   # MONITOR_DEFAULTTONEAREST
            # MONITORINFO: its own size, the screen's rectangle, its work area's (rcWork), then flags.
            $info = [int[]]::new(10)
            $info[0] = 40
            if ($monitor -ne [IntPtr]::Zero -and $native::GetMonitorInfo($monitor, $info) -ne 0) {
                $area = [System.Windows.Rect]::new($info[5] / $scale.M11, $info[6] / $scale.M22, ($info[7] - $info[5]) / $scale.M11, ($info[8] - $info[6]) / $scale.M22)
            }
        }
        $x = $area.Left + $area.Width / 2
        $y = $area.Top + $area.Height / 2
        $corner = 2   # DWMWCP_ROUND; refused before Windows 11, which leaves the corners square.
        $null = $native::DwmSetWindowAttribute($source.Handle, 33, [ref]$corner, 4)

        # Close-RepereSplash shuts the dispatcher down from the main thread, or sets Closing when it's too early for
        # that. 0x0050: SWP_NOACTIVATE and SWP_SHOWWINDOW.
        $State.Dispatcher = $dispatcher
        if ($State.Closing) { return }
        $null = $native::SetWindowPos($source.Handle, [IntPtr]::Zero, [int](($x - $width / 2) * $scale.M11), [int](($y - $height / 2) * $scale.M22),
                                      [int]($width * $scale.M11), [int]($height * $scale.M22), 0x0050)
        [System.Windows.Threading.Dispatcher]::Run()
    }
    catch { $State.Error = "$_" }
}.ToString()

function Show-RepereSplash([string]$LogoPath) {
    # Not where no one would see a window (a service, a task run without a session).
    if (-not [Environment]::UserInteractive) { return }
    try {
        $state = [hashtable]::Synchronized(@{ Closing = $false; Dispatcher = $null; Error = $null; Cursor = $null; Moved = $false; MainWindow = [IntPtr]::Zero })
        # Empty, it would run no script at all (NoLanguage).
        $sessionState = [System.Management.Automation.Runspaces.InitialSessionState]::Create()
        $sessionState.LanguageMode = 'FullLanguage'
        $runspace = [runspacefactory]::CreateRunspace($sessionState)
        $runspace.ApartmentState = 'STA'
        $runspace.Open()
        $shell = [powershell]::Create()
        $shell.Runspace = $runspace
        $null = $shell.AddScript($script:SplashScript).AddArgument($state).AddArgument((Tr 'Repère')).AddArgument((Tr 'Démarrage de Repère…'))
        $null = $shell.AddArgument((Get-SettingPath 'apparence.json')).AddArgument($LogoPath)
        $script:Splash = @{ State = $state; Shell = $shell; Run = $shell.BeginInvoke() }
    }
    catch { Write-Verbose "Écran de démarrage non affiché : $_" }
}

function Get-RepereLaunchCursor {
    # In pixels. $null without a splash, or before it read it.
    if ($script:Splash) { $script:Splash.State.Cursor }
}

function Close-RepereSplash([System.Windows.Window]$Window) {
    # Never having had the focus, the splash has none to hand on, unless it was dragged: its thread then brings $Window
    # in front (its handle given here), or has let it come in front.
    $splash = $script:Splash
    if (-not $splash) { return }
    $script:Splash = $null
    if ($Window) {
        $splash.State.MainWindow = [System.Windows.Interop.WindowInteropHelper]::new($Window).Handle
        if ($splash.State.Moved -and -not $Window.IsActive) { $null = $Window.Activate() }
    }
    $splash.State.Closing = $true
    if ($splash.State.Dispatcher) { $null = $splash.State.Dispatcher.BeginInvokeShutdown('Normal') }
    if ($splash.State.Error) { Write-Verbose "Écran de démarrage : $($splash.State.Error)" }
}
