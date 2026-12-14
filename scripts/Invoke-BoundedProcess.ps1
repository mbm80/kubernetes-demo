function Invoke-BoundedProcess {
    param([string] $Executable, [string[]] $Arguments, [int] $TimeoutMs)

    $start = [Diagnostics.ProcessStartInfo]::new($Executable)
    $start.UseShellExecute = $false
    $start.RedirectStandardOutput = $true
    foreach ($argument in $Arguments) { $start.ArgumentList.Add($argument) }

    $process = [Diagnostics.Process]::Start($start)
    try {
        $stdout = $process.StandardOutput.ReadToEndAsync()
        $finished = [Threading.Tasks.Task]::WhenAll([Threading.Tasks.Task[]]@(
            $process.WaitForExitAsync(), $stdout
        ))
        [void]$finished.WaitAsync([TimeSpan]::FromMilliseconds($TimeoutMs)).GetAwaiter().GetResult()
        if ($process.ExitCode -ne 0) { throw "$Executable exited with code $($process.ExitCode)." }
        $stdout.GetAwaiter().GetResult()
    }
    catch [TimeoutException] {
        try {
            # Stop the local process only, not a process inside the cluster.
            if (-not $process.HasExited) { $process.Kill() }
        }
        catch [InvalidOperationException] {
            if (-not $process.HasExited) { throw }
        }
        throw "Probe process exceeded ${TimeoutMs}ms."
    }
    finally {
        $process.Dispose()
    }
}
