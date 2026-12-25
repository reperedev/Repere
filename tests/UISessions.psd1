# The sessions of Test-RepereUI.ps1, each of which starts Repère afresh, in the order a full run goes through them: the
# names its -Only takes, that TestMap.psd1's UI lists give and that Test-Changed.ps1 passes on. Any of them can run
# alone or after any other (-Only), so CI can split them.
#   Seconds: about how long the session takes on CI (Test-RepereUI.ps1 says it for each at its end). CI
#            balances its shards by them (-Shard): update them when a session grows a lot.
#   Within:  a session whose checks another one runs too. It runs only in a run without that one (-Only).
# tests\Unit\TestMap.Tests.ps1 checks that this table and Test-RepereUI.ps1's sessions are the same.
@{
    Sessions = @(
        @{ Name = 'Search'; Seconds = 180 }
        @{ Name = 'Address'; Seconds = 35 }
        @{ Name = 'Unreachable'; Seconds = 20 }
        @{ Name = 'Parallel'; Seconds = 45 }
        @{ Name = 'Actions'; Seconds = 320 }
        @{ Name = 'SpecsDelay'; Seconds = 20 }
        @{ Name = 'MoveRootsLong'; Seconds = 30 }
        @{ Name = 'SingleDomain'; Seconds = 40 }
        @{ Name = 'Appearance'; Seconds = 135 }
        @{ Name = 'Column'; Seconds = 95 }
        @{ Name = 'Restart'; Seconds = 50 }
        @{ Name = 'Safeguards'; Seconds = 70 }
        @{ Name = 'Advanced'; Seconds = 30 }
        @{ Name = 'SearchMemory'; Seconds = 55 }
        @{ Name = 'UserPage'; Seconds = 145 }
        @{ Name = 'UserDetail'; Seconds = 180 }
        @{ Name = 'UserRemoval'; Seconds = 30 }
        @{ Name = 'ComputerDetail'; Seconds = 55 }
        @{ Name = 'GroupPage'; Seconds = 175 }
        @{ Name = 'DhcpPage'; Seconds = 70 }
        # Prendre la main… and Utilisateurs connectés…: Actions runs them.
        @{ Name = 'Shadow'; Seconds = 40; Within = 'Actions' }
        # The remote actions, which Actions runs too, then the prompts to turn WinRM on at larger text sizes, which only
        # this session runs: in a run with Actions, only those.
        @{ Name = 'Remote'; Seconds = 75 }
        @{ Name = 'WinRMError'; Seconds = 15 }
        # Caractéristiques: Actions runs it, after the right-click menu.
        @{ Name = 'Specs'; Seconds = 55; Within = 'Actions' }
        @{ Name = 'SpecsSccm'; Seconds = 50 }
        @{ Name = 'Limit'; Seconds = 60 }
        @{ Name = 'Settings'; Seconds = 65 }
        @{ Name = 'Changelog'; Seconds = 15 }
        @{ Name = 'SettingsSave'; Seconds = 80 }
        @{ Name = 'Copy'; Seconds = 40 }
        @{ Name = 'CopyButton'; Seconds = 30 }
        @{ Name = 'UnusedBox'; Seconds = 20 }
        @{ Name = 'BitLocker'; Seconds = 10 }
        @{ Name = 'NextName'; Seconds = 90 }
        @{ Name = 'Density'; Seconds = 40 }
    )
}
