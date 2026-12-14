$ErrorActionPreference = 'Stop'
$node = 'cluster-observatory-offline-control-plane'
$dockerContext = 'desktop-linux'

# The target is a fixed, labeled kind container with its own network namespace.
& (Join-Path $PSScriptRoot 'Assert-LabTarget.ps1') -Offline | Out-Null
$mode = docker --context $dockerContext container inspect $node --format '{{index .Config.Labels "io.x-k8s.kind.cluster"}}/{{.HostConfig.NetworkMode}}'
if ($LASTEXITCODE -ne 0 -or $mode -ne 'cluster-observatory-offline/kind') {
    throw "Refusing to isolate '$node': expected the offline kind node on the kind bridge."
}

foreach ($family in '-4', '-6') {
    docker --context $dockerContext exec $node ip $family route flush default
    if ($LASTEXITCODE -ne 0) { throw "Could not remove the $family default routes inside '$node'." }
}

# kind DNATs node and Pod queries to Docker's embedded resolver. Drop that
# relay after DNAT, without blocking the separate Kubernetes DNS Service.
$rule = @('INPUT', '-d', '127.0.0.11/32', '-j', 'REJECT')
docker --context $dockerContext exec $node iptables -w 5 -C @rule 2>$null
if ($LASTEXITCODE -eq 1) {
    docker --context $dockerContext exec $node iptables -w 5 -I @rule
}
if ($LASTEXITCODE -ne 0) { throw "Could not block Docker's DNS relay inside '$node'." }

Write-Output "Isolated ${node}: no default routes or Docker DNS relay."
