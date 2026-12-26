# How Repère stops what runs in the background. PCSpecs.ps1 loads it in its own runspace too, and the reads that need it
# are given its function.

function Stop-Shell([powershell]$Shell) {
    # Doesn't wait: what's stuck on a computer may only end on its own, and its handle says when. Never BeginStop: a
    # command that ends at that very moment makes PowerShell's stop fail on a thread where nothing catches it, which
    # closes Repère without a message (PowerShell/PowerShell#28299). Stop, in a task, keeps the error to itself.
    $null = [System.Threading.Tasks.Task]::Factory.StartNew([Action]$Shell.Stop, [System.Threading.CancellationToken]::None,
        [System.Threading.Tasks.TaskCreationOptions]::LongRunning, [System.Threading.Tasks.TaskScheduler]::Default)
}
