#Requires -Version 7.2
$ErrorActionPreference = 'Stop'
$project = Split-Path -Parent $PSScriptRoot
$scripts = Join-Path $project 'scripts'
. (Join-Path $scripts 'Invoke-BoundedProcess.ps1')
$lab = & (Join-Path $scripts 'Assert-LabTarget.ps1') -Offline
$target = @('--kubeconfig', $lab.Kubeconfig, '--context', $lab.Context)
$kubectl = (Get-Command kubectl -CommandType Application).Source
$node = 'cluster-observatory-offline-control-plane'
$images = @('cluster-observatory:m2-v1', 'cluster-observatory:demo-v2')
$workloads = @(
    @{ Namespace = 'observatory'; Name = 'observatory' }
    @{ Namespace = 'observatory-demo'; Name = 'sample' }
)

function Invoke-OfflineKube {
    $result = kubectl @target @args
    if ($LASTEXITCODE -ne 0) { throw "kubectl $args failed ($LASTEXITCODE)." }
    $result
}

function Assert-IsolatedNode {
    $nodes = @(Invoke-OfflineKube get nodes -o name --request-timeout=8s)
    if ($nodes.Count -ne 1 -or $nodes[0] -cne "node/$node") {
        throw "Expected the dedicated offline node '$node'; got '$nodes'."
    }

    foreach ($family in '-4', '-6') {
        $route = docker --context desktop-linux exec $node ip $family route show default
        if ($LASTEXITCODE -ne 0 -or $route) {
            throw "Could not confirm absence of a $family default route on '$node': $route"
        }
    }
    docker --context desktop-linux exec $node iptables -w 5 -C INPUT -d 127.0.0.11/32 -j REJECT
    if ($LASTEXITCODE -ne 0) { throw "Docker DNS relay is not blocked inside '$node'." }
    Write-Output "PASS: $node has no IPv4 or IPv6 default route, and the Docker DNS relay is blocked."
}

function Get-WorkloadPods {
    param($Workload)
    $namespace = Invoke-OfflineKube get namespace $Workload.Namespace --ignore-not-found -o name --request-timeout=8s
    if ($namespace) {
        $json = Invoke-OfflineKube -n $Workload.Namespace get pods -l "app=$($Workload.Name)" -o json --request-timeout=8s
        (($json -join "`n") | ConvertFrom-Json).items
    }
}

Assert-IsolatedNode
"PowerShell $($PSVersionTable.PSVersion)"
& (Join-Path $project '.tools/kind-v0.33.0.exe') version
if ($LASTEXITCODE -ne 0) { throw 'Could not get kind version.' }
docker --context desktop-linux version --format 'Docker engine {{.Server.Version}}'
if ($LASTEXITCODE -ne 0) { throw 'Could not get Docker engine version.' }
docker --context desktop-linux container inspect $node --format 'Node image {{.Config.Image}} ({{.Image}})'
if ($LASTEXITCODE -ne 0) { throw 'Could not get offline node image identity.' }
Invoke-OfflineKube version --request-timeout=8s
foreach ($image in $images) {
    docker --context desktop-linux image inspect $image --format "$image {{.Id}}"
    if ($LASTEXITCODE -ne 0) { throw "Prepare '$image' before running the offline rehearsal." }
}

$previous = @{}
foreach ($workload in $workloads) {
    $previous[$workload.Name] = @((Get-WorkloadPods $workload).metadata.uid | Where-Object { $_ })
}

& (Join-Path $scripts 'Deploy-Dashboard.ps1') -Offline

$socketProbe = @'
import os
import socket

for address in ("1.1.1.1", "8.8.8.8"):
    try:
        with socket.create_connection((address, 443), timeout=2):
            raise SystemExit(f"Unexpected public TCP connection to {address}:443")
    except OSError as error:
        print(f"Blocked {address}:443 ({type(error).__name__})")

os.environ["RES_OPTIONS"] = "timeout:1 attempts:1"
try:
    socket.getaddrinfo("www.iana.org.", 443)
except socket.gaierror as error:
    print(f"External DNS lookup failed: {error}")
else:
    raise SystemExit("Unexpected external DNS resolution")
'@

# Repeat runs replace pre-existing Pods to prove fresh startup while offline.
foreach ($workload in $workloads) {
    $deployment = "deployment/$($workload.Name)"
    if ($previous[$workload.Name].Count -gt 0) {
        Invoke-OfflineKube -n $workload.Namespace rollout restart $deployment --request-timeout=8s
        Invoke-OfflineKube -n $workload.Namespace rollout status $deployment --timeout=120s
    }
    $pods = @(Get-WorkloadPods $workload | Where-Object { -not $_.metadata.deletionTimestamp })
    if ($pods.Count -ne 1 -or $pods[0].metadata.uid -in $previous[$workload.Name] -or
        $pods[0].spec.containers[0].imagePullPolicy -cne 'Never' -or
        $pods[0].status.containerStatuses[0].ready -ne $true) {
        throw "Expected a new Ready Pod for $deployment with imagePullPolicy Never."
    }
    $pod = $pods[0]
    "PASS: New Ready Pod $($pod.metadata.name), UID $($pod.metadata.uid), image $($pod.status.containerStatuses[0].imageID)."
    $probeArgs = $target + @(
        '-n', $workload.Namespace, 'exec', '--request-timeout=18s', "pod/$($pod.metadata.name)",
        '--', 'timeout', '12s', 'python', '-c', $socketProbe
    )
    try {
        Invoke-BoundedProcess $kubectl $probeArgs 20000
    }
    catch {
        throw "Offline connectivity probe failed in $($workload.Namespace)/$($pod.metadata.name): $_"
    }
}

# Forward to a free loopback port and stop only the kubectl process we start.
$start = [Diagnostics.ProcessStartInfo]::new($kubectl)
$start.UseShellExecute = $false
$start.RedirectStandardOutput = $true
$forwardArgs = $target + @('-n', 'observatory', 'port-forward', 'service/observatory', ':8080', '--address', '127.0.0.1')
foreach ($arg in $forwardArgs) { $start.ArgumentList.Add($arg) }
$forward = [Diagnostics.Process]::Start($start)
try {
    $line = $forward.StandardOutput.ReadLineAsync().WaitAsync([TimeSpan]::FromSeconds(15)).GetAwaiter().GetResult()
    if ($line -notmatch '^Forwarding from 127\.0\.0\.1:(\d+) -> 8080$') {
        throw "Offline dashboard port-forward failed to start: $line"
    }
    $port = [int]$Matches[1]
    [void]$forward.StandardOutput.ReadToEndAsync()
    & (Join-Path $PSScriptRoot 'Test-Dashboard.ps1') -Offline -Port $port
    & (Join-Path $scripts 'Invoke-Demo.ps1') -Offline -DashboardPort $port
    Assert-IsolatedNode
    'PASS: Offline deployment, dashboard checks, and Kubernetes demonstrations.'
}
finally {
    try {
        if (-not $forward.HasExited) { $forward.Kill() }
    }
    finally {
        $forward.Dispose()
    }
}
