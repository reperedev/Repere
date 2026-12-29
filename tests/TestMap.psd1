# Which tests exercise each of Repère's files, for Test-Changed.ps1: the unit tests to run for a change to that file
# (Unit: tests\Unit\<name>.Tests.ps1), and the sessions of Test-RepereUI.ps1 that go through it (UI: its -Only names).
# '*' is all of them: a file everything loads or goes through. A file of tests\Unit is its own test, and changes to
# LoadRepere.ps1 or TestSetup.ps1 run them all. Always: run for any change to Repère's files or its tests, as they
# check the whole repo (its encoding, its English texts, this map).
# tests\Unit\TestMap.Tests.ps1 checks that every file of src has its entry here, that each name exists, and that every
# unit test file is listed for at least one file: add a new file's entry when adding the file.
@{
    Always = @('StaticChecks', 'Language', 'TestMap')

    Files  = @{
        # Everything loads or goes through these: the main script, the background reads, the settings, the texts, the
        # errors' French, the fake AD every test uses.
        'src/Repere - Recherche PC AD par description.ps1' = @{ Unit = '*'; UI = '*' }
        'src/Background.ps1'                               = @{ Unit = '*'; UI = 'Parallel', 'Copy', 'CopyButton', 'Actions' }
        'src/StopShell.ps1'                                = @{ Unit = 'StopShell', 'PCSpecs', 'Sccm', 'NextName', 'Sessions', 'SearchPage', 'Dhcp', 'DhcpPage', 'SpecsWindow', 'Helpers'; UI = 'Parallel', 'Actions', 'Specs', 'SpecsDelay' }
        'src/Settings.ps1'                                 = @{ Unit = '*'; UI = 'Settings', 'SettingsSave', 'SearchMemory', 'Appearance' }
        'src/Language.ps1'                                 = @{ Unit = '*'; UI = 'Changelog', 'Search' }
        'src/FakeAD/FakeAD.psm1'                           = @{ Unit = '*'; UI = '*' }
        'src/Errors.ps1'                                   = @{ Unit = 'Errors', 'RemoteAccess', 'NextName', 'Laps', 'Dhcp', 'DhcpPage', 'ComputerDhcp'; UI = 'Actions', 'Remote', 'UserPage' }
        'src/Language.en.psd1'                             = @{ Unit = 'Language'; UI = @() }

        # Ordinateurs: the page, its search, its actions and their windows.
        'src/ComputerPage.ps1'                             = @{ Unit = 'SearchPage', 'Export', 'Helpers', 'AdvancedSearch', 'Timeouts', 'SecurityFilters', 'PCSpecs', 'ComputerDetails', 'Dhcp'; UI = 'Search', 'Address', 'Unreachable', 'Limit', 'SearchMemory', 'SingleDomain', 'ComputerDetail' }
        'src/AdvancedSearch.ps1'                           = @{ Unit = 'AdvancedSearch', 'Helpers', 'SecurityFilters'; UI = 'Advanced', 'Search' }
        'src/ComputerActions.ps1'                          = @{ Unit = 'ComputerGuard', 'ComputerWrite', 'ConfirmMany', 'Laps', 'MoveTarget', 'BitLocker', 'RemoteAccess', 'SecurityRemote', 'ADFidelity', 'Notices'; UI = 'Actions', 'Remote', 'Safeguards', 'MoveRootsLong', 'SpecsDelay', 'Specs', 'SpecsSccm', 'ComputerDetail' }
        # Accès rapide, at the top of the right-click menu: Actions tests it with the rest of the menu.
        'src/QuickAccess.ps1'                              = @{ Unit = 'QuickAccess'; UI = 'Actions' }
        'src/OuTree.ps1'                                   = @{ Unit = 'OuTree', 'MoveTarget'; UI = 'Actions', 'Settings', 'MoveRootsLong', 'SpecsDelay', 'Advanced', 'Unreachable' }
        'src/ComputerDetails.ps1'                          = @{ Unit = 'ComputerDetails', 'ComputerDhcp', 'DhcpReadOnly', 'Timeouts', 'SecuritySecrets'; UI = 'ComputerDetail', 'DhcpPage' }
        'src/BitLockerDialog.ps1'                          = @{ Unit = 'BitLocker', 'Timeouts', 'SecurityRendering', 'ComputerDetails'; UI = 'BitLocker', 'CopyButton' }
        'src/LapsDialog.ps1'                               = @{ Unit = 'Laps', 'ComputerDetails', 'SecuritySecrets'; UI = 'Actions', 'Parallel', 'CopyButton', 'ComputerDetail' }
        'src/GroupsDialog.ps1'                             = @{ Unit = 'Groups', 'ComputerGuard', 'ComputerDetails'; UI = 'Actions', 'ComputerDetail' }
        'src/SelectionGroups.ps1'                          = @{ Unit = 'SelectionGroups'; UI = 'Actions', 'UserPage' }
        'src/RestartDialog.ps1'                            = @{ Unit = 'Restart'; UI = 'Restart', 'SettingsSave' }
        'src/RemoteAccess.ps1'                             = @{ Unit = 'RemoteAccess', 'SecurityRemote'; UI = 'Remote', 'WinRMError', 'Specs' }
        'src/ShadowSession.ps1'                            = @{ Unit = 'Sessions', 'Helpers', 'RemoteAccess', 'SecurityRemote'; UI = 'Shadow' }
        'src/PCSpecs.ps1'                                  = @{ Unit = 'PCSpecs', 'Sccm'; UI = 'Specs', 'SpecsDelay', 'SpecsSccm' }
        'src/SpecsWindow.ps1'                              = @{ Unit = 'PCSpecs', 'SpecsWindow', 'SecurityRendering'; UI = 'Specs', 'SpecsDelay', 'WinRMError', 'SpecsSccm' }
        'src/NextName.ps1'                                 = @{ Unit = 'NextName', 'SecurityFilters'; UI = 'NextName', 'UnusedBox' }
        'src/FakeAD/FakeSccm.psm1'                         = @{ Unit = 'NextName', 'FakeAD', 'Sccm', 'SccmProbe'; UI = 'NextName', 'SettingsSave', 'SpecsSccm' }
        # What asks SCCM: Prochain nom…, Caractéristiques' inventory, Paramètres › SCCM › Tester.
        'src/Sccm.ps1'                                     = @{ Unit = 'Sccm', 'NextName', 'PCSpecs', 'Notices'; UI = 'SpecsSccm', 'NextName', 'SettingsSave' }

        # What reads the DHCP servers (the DHCP tab, a computer's Propriétés), the tab, and the fake module that stands in for theirs.
        'src/Dhcp.ps1'                                     = @{ Unit = 'Dhcp', 'DhcpReadOnly', 'ComputerDhcp', 'DhcpPage', 'DhcpMap'; UI = 'DhcpPage', 'ComputerDetail' }
        'src/FakeAD/FakeDhcp.psm1'                         = @{ Unit = 'Dhcp', 'DhcpReadOnly', 'ComputerDhcp', 'DhcpPage', 'DhcpProbe'; UI = 'DhcpPage', 'ComputerDetail' }
        'src/DhcpPage.ps1'                                 = @{ Unit = 'DhcpPage', 'Dhcp', 'DhcpReadOnly'; UI = 'DhcpPage' }
        'src/DhcpAnswer.ps1'                               = @{ Unit = 'DhcpPage', 'DhcpReadOnly'; UI = 'DhcpPage' }
        'src/DhcpMap.ps1'                                  = @{ Unit = 'DhcpMap', 'DhcpReadOnly', 'DhcpPage'; UI = 'DhcpPage' }

        # Utilisateurs and Groupes.
        'src/UserPage.ps1'                                 = @{ Unit = 'ScreenReader', 'UserPage', 'UserPassword', 'ConfirmMany', 'Timeouts', 'UserDetails', 'SecuritySecrets', 'ADFidelity', 'UserRemoval'; UI = 'UserPage', 'UserRemoval', 'UnusedBox' }
        'src/UserDetails.ps1'                              = @{ Unit = 'UserDetails', 'UserPassword', 'Timeouts', 'Groups', 'ComputerWrite', 'SecurityRendering', 'SecurityFilters', 'UserRemoval'; UI = 'UserDetail', 'UserRemoval', 'UserPage', 'GroupPage', 'ComputerDetail' }
        'src/UserRemoval.ps1'                              = @{ Unit = 'UserRemoval', 'Timeouts', 'ADFidelity'; UI = 'UserRemoval', 'UserPage', 'UserDetail' }
        'src/GroupCompare.ps1'                             = @{ Unit = 'GroupCompare', 'SecurityRendering'; UI = 'UserPage' }
        'src/GroupPage.ps1'                                = @{ Unit = 'ScreenReader', 'Groups'; UI = 'GroupPage' }
        'src/GroupDetails.ps1'                             = @{ Unit = 'Groups', 'ConfirmMany', 'Timeouts', 'SecurityFilters'; UI = 'GroupPage' }

        # What the pages share (the DHCP tab uses its columns, filters, export and copies).
        'src/SearchPage.ps1'                               = @{ Unit = 'SearchPage', 'Export', 'Settings', 'Timeouts', 'Helpers', 'ComputerGuard', 'SecurityFilters', 'UserRemoval', 'DhcpPage'; UI = 'Search', 'Limit', 'SearchMemory', 'UserPage', 'GroupPage', 'DhcpPage' }
        'src/ColumnFilter.ps1'                             = @{ Unit = 'ColumnFilter', 'DhcpPage'; UI = 'Column' }
        'src/GridText.ps1'                                 = @{ Unit = 'DhcpPage'; UI = 'Copy' }

        # The window, its look and Paramètres.
        'src/Theme.ps1'                                    = @{ Unit = 'Theme', 'Helpers', 'Settings', 'SecuritySecrets', 'DhcpPage', 'ComputerDhcp'; UI = 'Appearance', 'Density' }
        'src/SettingsWindow.ps1'                           = @{ Unit = 'Settings', 'SecurityLauncher', 'SecuritySecrets'; UI = 'Settings', 'SettingsSave', 'Appearance' }
        'src/Changelog.ps1'                                = @{ Unit = 'Changelog'; UI = 'Changelog' }
        'src/Splash.ps1'                                   = @{ Unit = 'Startup'; UI = 'Search' }
        'src/Taskbar.ps1'                                  = @{ Unit = 'Helpers'; UI = 'Search' }

        # Outside src.
        'Repère.cmd'                                       = @{ Unit = 'Launcher', 'SecurityLauncher'; UI = @() }
        'CHANGELOG.md'                                     = @{ Unit = 'Changelog'; UI = 'Changelog' }
        'CHANGELOG.en.md'                                  = @{ Unit = 'Changelog'; UI = 'Changelog' }
        'src/changelog/dhcp.fr.png'                        = @{ Unit = 'Changelog'; UI = 'Changelog' }
        'src/changelog/dhcp.en.png'                        = @{ Unit = 'Changelog'; UI = 'Changelog' }
        'src/changelog/theme.fr.png'                       = @{ Unit = 'Changelog'; UI = 'Changelog' }
        'src/changelog/theme.en.png'                       = @{ Unit = 'Changelog'; UI = 'Changelog' }
        'src/changelog/themes.fr.png'                      = @{ Unit = 'Changelog'; UI = 'Changelog' }
        'src/changelog/themes.en.png'                      = @{ Unit = 'Changelog'; UI = 'Changelog' }
        'tools/Test-SccmInventory.ps1'                     = @{ Unit = 'SccmProbe'; UI = @() }
        'tools/Test-DhcpRead.ps1'                          = @{ Unit = 'DhcpProbe', 'DhcpReadOnly'; UI = @() }
        'tests/Unit/LoadRepere.ps1'                        = @{ Unit = '*'; UI = @() }
        'tests/Unit/TestSetup.ps1'                         = @{ Unit = '*'; UI = @() }
        'tests/Unit/StaticAnalysis.ps1'                    = @{ Unit = 'StaticChecks', 'Language'; UI = @() }
        # Every session only when UISelection.ps1 can't tell which ones the change goes through.
        'tests/Test-RepereUI.ps1'                          = @{ Unit = 'TestMap'; UI = '*' }
        # Which sessions run, where CI runs them.
        'tests/UISessions.psd1'                            = @{ Unit = 'TestMap'; UI = '*' }
        '.github/workflows/lint.yml'                       = @{ Unit = 'TestMap'; UI = '*' }
        'tests/TestMap.psd1'                               = @{ Unit = 'TestMap'; UI = @() }
        'tests/Test-Changed.ps1'                           = @{ Unit = 'TestMap'; UI = @() }
        'tests/Get-UnitShard.ps1'                          = @{ Unit = 'TestMap'; UI = @() }
        'tests/UISelection.ps1'                            = @{ Unit = 'TestMap'; UI = @() }
        '.githooks/pre-push'                               = @{ Unit = 'TestMap'; UI = @() }
        'PSScriptAnalyzerSettings.psd1'                    = @{ Unit = 'StaticChecks'; UI = @() }
    }
}
