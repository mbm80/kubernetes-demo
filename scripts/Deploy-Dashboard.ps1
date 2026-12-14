param([switch] $Offline)

$ErrorActionPreference = 'Stop'
$project = Split-Path -Parent $PSScriptRoot
$lab = & (Join-Path $PSScriptRoot 'Assert-LabTarget.ps1') -Offline:$Offline
$kind = Join-Path $project '.tools/kind-v0.33.0.exe'
$target = @('--kubeconfig', $lab.Kubeconfig, '--context', $lab.Context)
$cluster = 'cluster-observatory'
$images = @('cluster-observatory:m2-v1')
if ($Offline) {
    $cluster = 'cluster-observatory-offline'
    $images += 'cluster-observatory:demo-v2'
}

$previousContext = $env:DOCKER_CONTEXT
$previousProvider = $env:KIND_EXPERIMENTAL_PROVIDER
try {
    $env:DOCKER_CONTEXT = 'desktop-linux'
    $env:KIND_EXPERIMENTAL_PROVIDER = 'docker'
    & $kind load docker-image @images --name $cluster
    if ($LASTEXITCODE -ne 0) { throw 'Loading the dashboard image into kind failed.' }
}
finally {
    $env:DOCKER_CONTEXT = $previousContext
    $env:KIND_EXPERIMENTAL_PROVIDER = $previousProvider
}

$manifests = Join-Path $project 'k8s/dashboard'
foreach ($file in 'namespaces.yaml', 'rbac.yaml', 'observer.yaml', 'demo.yaml') {
    kubectl @target apply -f (Join-Path $manifests $file)
    if ($LASTEXITCODE -ne 0) { throw "Applying '$file' failed." }
}

foreach ($workload in @(
    @{ Namespace = 'observatory'; Deployment = 'observatory' }
    @{ Namespace = 'observatory-demo'; Deployment = 'sample' }
)) {
    kubectl @target -n $workload.Namespace rollout status "deployment/$($workload.Deployment)" --timeout=120s
    if ($LASTEXITCODE -ne 0) { throw "Deployment '$($workload.Deployment)' did not become ready." }
}
