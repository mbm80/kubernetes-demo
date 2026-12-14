param([ValidateRange(1, 65535)][int] $DashboardPort = 18080)

$ErrorActionPreference = 'Stop'
$lab = & (Join-Path $PSScriptRoot 'Assert-LabTarget.ps1')
$target = @('--kubeconfig', $lab.Kubeconfig, '--context', $lab.Context)
$demo = 'observatory-demo'
$workload = 'deployment/sample'
$v1Image = 'cluster-observatory:m2-v1'
$v2Image = 'cluster-observatory:demo-v2'
$snapshotUrl = "http://127.0.0.1:$DashboardPort/api/snapshot"

function Invoke-Kube {
    $result = kubectl @target --request-timeout=8s @args
    if ($LASTEXITCODE -ne 0) { throw "kubectl $args failed ($LASTEXITCODE)." }
    $result
}

function Get-Deployment {
    (Invoke-Kube -n $demo get $workload -o json) -join "`n" | ConvertFrom-Json
}

function Get-SamplePods {
    $data = (Invoke-Kube -n $demo get pods -l app=sample -o json) -join "`n" | ConvertFrom-Json
    $data.items
}

function Get-Dashboard {
    $data = Invoke-RestMethod -Uri $snapshotUrl -TimeoutSec 10
    if ($data.state -ne 'current' -or $data.snapshot.namespace -ne $demo) {
        throw "Expected a current dashboard snapshot for namespace '$demo'; got '$($data.state)'."
    }
    $data.snapshot
}

function Wait-Sample {
    param([int] $Replicas, [string] $Image, [string] $ReplacedUid)

    $deadline = [Diagnostics.Stopwatch]::StartNew()
    do {
        $deployment = Get-Deployment
        $pods = @(Get-SamplePods | Where-Object { -not $_.metadata.deletionTimestamp })
        $readyPods = @($pods | Where-Object {
            $_.spec.containers[0].image -ceq $Image -and
            $_.metadata.uid -cne $ReplacedUid -and
            ($_.status.conditions | Where-Object type -CEQ 'Ready').status -ceq 'True'
        })
        $display = Get-Dashboard
        $shown = $display.deployments | Where-Object name -CEQ 'sample'
        $shownPods = @($display.pods | Where-Object {
            $_.ready -ceq 'True' -and $Image -cin $_.images
        })
        $podIds = ($readyPods.metadata.uid | Sort-Object) -join ','
        $shownIds = ($shownPods.uid | Sort-Object) -join ','

        if ($deployment.status.observedGeneration -eq $deployment.metadata.generation -and
            $deployment.spec.replicas -eq $Replicas -and
            $deployment.spec.template.spec.containers[0].image -ceq $Image -and
            $deployment.status.updatedReplicas -eq $Replicas -and
            $deployment.status.availableReplicas -eq $Replicas -and
            $pods.Count -eq $Replicas -and $readyPods.Count -eq $Replicas -and
            $shown.desired -eq $Replicas -and $shown.ready -eq $Replicas -and
            $shown.available -eq $Replicas -and $podIds -ceq $shownIds) {
            Write-Host "Kubernetes and dashboard: $Replicas available on $Image; Pod UIDs: $podIds"
            return $readyPods
        }
        Start-Sleep -Seconds 1
    } while ($deadline.Elapsed.TotalSeconds -lt 120)

    throw ("Timed out waiting for $Replicas available on $Image. " +
        "Last Kubernetes desired/updated/available: $($deployment.spec.replicas)/" +
        "$($deployment.status.updatedReplicas)/$($deployment.status.availableReplicas); " +
        "dashboard desired/ready/available: $($shown.desired)/$($shown.ready)/$($shown.available).")
}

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
        # This is our local kubectl process, not a workload process.
        try {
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

function Wait-ServiceVersion {
    param([string] $Version)

    # Read through the ClusterIP Service from inside the cluster, bypassing the
    # observer API and its view of Kubernetes objects.
    $probe = "import urllib.request; print(urllib.request.urlopen('http://sample.observatory-demo.svc.cluster.local:8080/', timeout=4).read().decode())"
    $kubectl = (Get-Command kubectl -CommandType Application).Source
    $arguments = $target + @(
        '--request-timeout=8s', '-n', 'observatory', 'exec', 'deployment/observatory',
        '--', 'python', '-c', $probe
    )
    $budgetMs = 20000
    $deadline = [Diagnostics.Stopwatch]::StartNew()
    while ($deadline.ElapsedMilliseconds -lt $budgetMs) {
        try {
            $attemptMs = [Math]::Clamp($budgetMs - $deadline.ElapsedMilliseconds, 1, 8000)
            $result = Invoke-BoundedProcess $kubectl $arguments $attemptMs |
                ConvertFrom-Json
            if ($result.version -ceq $Version) {
                Write-Host "Sample Service responded: $Version"
                return
            }
            $lastResult = "Received '$($result.version)'."
        }
        catch {
            $lastResult = $_.Exception.Message
        }
        Start-Sleep -Milliseconds ([Math]::Clamp($budgetMs - $deadline.ElapsedMilliseconds, 0, 1000))
    }
    throw "Sample Service did not serve '$Version' within 20 seconds. Last result: $lastResult"
}

function Wait-RollingOverlap {
    $deadline = [Diagnostics.Stopwatch]::StartNew()
    do {
        $pods = (Get-Dashboard).pods
        $old = $pods | Where-Object { $v1Image -cin $_.images -and $_.ready -ceq 'True' }
        $new = $pods | Where-Object { $v2Image -cin $_.images }
        if ($old -and $new) {
            Write-Host "Rolling update: dashboard shows ready old Pod '$($old.name)' alongside new Pod '$($new.name)'."
            return
        }
        Start-Sleep -Milliseconds 500
    } while ($deadline.Elapsed.TotalSeconds -lt 30)

    throw 'The dashboard did not show an old Ready Pod alongside a new Pod within 30 seconds.'
}

$initial = Get-Deployment
$container = $initial.spec.template.spec.containers | Where-Object name -CEQ 'sample'
if ($initial.spec.replicas -ne 1 -or $container.image -cne $v1Image -or
    $initial.spec.minReadySeconds -lt 10) {
    throw 'Expected the prepared one-replica v1 baseline. See the M3 setup in README.md.'
}
Wait-Sample -Replicas 1 -Image $v1Image | Out-Null
Wait-ServiceVersion v1
$v1Revision = (Get-Deployment).metadata.annotations.'deployment.kubernetes.io/revision'
if (-not $v1Revision) { throw 'The v1 Deployment has no revision to roll back to.' }

$completed = $false
try {
    Invoke-Kube -n $demo scale $workload --current-replicas=1 --replicas=3
    Wait-Sample -Replicas 3 -Image $v1Image | Out-Null
    Invoke-Kube -n $demo scale $workload --current-replicas=3 --replicas=1
    $oldPod = Wait-Sample -Replicas 1 -Image $v1Image

    Invoke-Kube -n $demo delete "pod/$($oldPod.metadata.name)" --wait=false
    $replacement = Wait-Sample -Replicas 1 -Image $v1Image -ReplacedUid $oldPod.metadata.uid
    Write-Host "Self-healing: $($oldPod.metadata.uid) -> $($replacement.metadata.uid); desired replicas stayed at 1."

    # Switch the Pod template once. Use the version baked into the v2 image
    # rather than retaining the original v1 environment override.
    $patch = @{
        spec = @{ template = @{ spec = @{ containers = @(
            @{ name = 'sample'; image = $v2Image; env = @(@{ name = 'DEMO_VERSION'; '$patch' = 'delete' }) }
        ) } } }
    } | ConvertTo-Json -Depth 10 -Compress
    Invoke-Kube -n $demo patch $workload --type=strategic --patch $patch
    Wait-RollingOverlap
    Wait-Sample -Replicas 1 -Image $v2Image | Out-Null
    Wait-ServiceVersion v2

    Invoke-Kube -n $demo rollout undo $workload "--to-revision=$v1Revision"
    Wait-Sample -Replicas 1 -Image $v1Image | Out-Null
    Wait-ServiceVersion v1
    $completed = $true
    Write-Host 'PASS: All demonstrations completed; the sample is back to one available v1 replica.'
}
finally {
    if (-not $completed) {
        try {
            $project = Split-Path -Parent $PSScriptRoot
            Invoke-Kube apply -f (Join-Path $project 'k8s/dashboard/demo.yaml')
            # Use Kubernetes alone for recovery, even when the dashboard was the failure.
            kubectl @target -n $demo rollout status $workload --timeout=120s
            if ($LASTEXITCODE -ne 0) { throw 'The baseline rollout did not finish.' }
            Wait-ServiceVersion v1
            Write-Warning 'Scenario failed; the sample v1 baseline was restored.'
        }
        catch {
            Write-Warning "Scenario failed and baseline recovery was unsuccessful: $_"
        }
    }
}
