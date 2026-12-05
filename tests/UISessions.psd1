# The sessions of Test-RepereUI.ps1, each of which starts Repère afresh, in the order a full run goes through them: the
# names its -Only takes, that TestMap.psd1's UI lists give and that Test-Changed.ps1 passes on. Any of them can run
# alone or after any other (-Only), so CI can split them.
#   Seconds: about how long the session took in a full run on this machine (Test-RepereUI.ps1 says it for each at its
#            end). CI balances its shards by them (-Shard): update them when a session grows a lot.
#   Within:  a session whose checks another one runs too. It runs only in a run without that one (-Only).
# tests\Unit\TestMap.Tests.ps1 checks that this table and Test-RepereUI.ps1's sessions are the same.
@{
    Sessions = @(
        @{ Name = 'Search'; Seconds = 240 }
        @{ Name = 'Address'; Seconds = 30 }
        @{ Name = 'Unreachable'; Seconds = 30 }
        @{ Name = 'Parallel'; Seconds = 60 }
        @{ Name = 'Actions'; Seconds = 420 }
        @{ Name = 'SpecsDelay'; Seconds = 60 }
        @{ Name = 'MoveRootsLong'; Seconds = 30 }
        @{ Name = 'SingleDomain'; Seconds = 15 }
        @{ Name = 'Appearance'; Seconds = 180 }
        @{ Name = 'Column'; Seconds = 120 }
        @{ Name = 'Restart'; Seconds = 45 }
        @{ Name = 'Safeguards'; Seconds = 90 }
        @{ Name = 'Advanced'; Seconds = 60 }
        @{ Name = 'SearchMemory'; Seconds = 60 }
        @{ Name = 'UserPage'; Seconds = 300 }
        @{ Name = 'UserDetail'; Seconds = 240 }
        @{ Name = 'UserRemoval'; Seconds = 90 }
        @{ Name = 'ComputerDetail'; Seconds = 90 }
        @{ Name = 'GroupPage'; Seconds = 180 }
        # Prendre la main… and Utilisateurs connectés…: Actions runs them.
        @{ Name = 'Shadow'; Seconds = 60; Within = 'Actions' }
        # The remote actions, which Actions runs too, then the prompts to turn WinRM on at larger text sizes, which only
        # this session runs: in a run with Actions, only those.
        @{ Name = 'Remote'; Seconds = 60 }
        @{ Name = 'WinRMError'; Seconds = 30 }
        # Caractéristiques: Actions runs it, after the right-click menu.
        @{ Name = 'Specs'; Seconds = 60; Within = 'Actions' }
        @{ Name = 'SpecsSccm'; Seconds = 90 }
        @{ Name = 'Limit'; Seconds = 60 }
        @{ Name = 'Settings'; Seconds = 120 }
        @{ Name = 'Changelog'; Seconds = 30 }
        @{ Name = 'SettingsSave'; Seconds = 90 }
        @{ Name = 'Copy'; Seconds = 60 }
        @{ Name = 'CopyButton'; Seconds = 60 }
        @{ Name = 'UnusedBox'; Seconds = 45 }
        @{ Name = 'BitLocker'; Seconds = 20 }
        @{ Name = 'NextName'; Seconds = 120 }
        @{ Name = 'Density'; Seconds = 45 }
    )
}
