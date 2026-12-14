param([switch] $Offline)

$ErrorActionPreference = 'Stop'

$project = Split-Path -Parent $PSScriptRoot
$kind = Join-Path $project '.tools/kind-v0.33.0.exe'
$config = Join-Path $project 'k8s/kind.yaml'
$kubeconfig = Join-Path $project '.local/kubeconfig'
$cluster = 'cluster-observatory'
$dockerContext = 'desktop-linux'
if ($Offline) {
    $cluster = 'cluster-observatory-offline'
    $kubeconfig = Join-Path $project '.local/kubeconfig-offline'
}

if (Test-Path -LiteralPath $kubeconfig) {
    throw "Kubeconfig already exists: $kubeconfig. Use the existing lab or request an approved reset."
}
if (-not (Test-Path -LiteralPath $kind -PathType Leaf)) {
    throw 'The pinned kind executable is missing. See the M1 preparation instructions in README.md.'
}

$engine = docker --context $dockerContext info --format '{{.OSType}}/{{.Architecture}}'
if ($LASTEXITCODE -ne 0 -or $engine -ne 'linux/x86_64') {
    throw "Docker context '$dockerContext' must point to a running Linux x86_64 engine."
}

$previousContext = $env:DOCKER_CONTEXT
$previousProvider = $env:KIND_EXPERIMENTAL_PROVIDER
$previousNetwork = $env:KIND_EXPERIMENTAL_DOCKER_NETWORK
try {
    $env:DOCKER_CONTEXT = $dockerContext
    $env:KIND_EXPERIMENTAL_PROVIDER = 'docker'
    if ($Offline) { $env:KIND_EXPERIMENTAL_DOCKER_NETWORK = $null }

    $clusters = & $kind get clusters
    if ($LASTEXITCODE -ne 0) { throw 'Could not list kind clusters.' }
    if ($cluster -in $clusters) {
        throw "kind cluster '$cluster' already exists. Refusing to replace it."
    }

    if ($Offline) {
        # Check the pinned image so kind has no reason to pull it.
        $nodeImage = Get-Content -LiteralPath $config |
            Select-String '^\s*image:\s+(\S+)$' | ForEach-Object { $_.Matches[0].Groups[1].Value }
        docker --context $dockerContext image inspect $nodeImage --format '{{.Id}}' | Out-Null
        if ($LASTEXITCODE -ne 0) { throw 'The pinned node image must already be in Docker for the offline lab.' }
    }

    New-Item -ItemType Directory -Force -Path (Split-Path -Parent $kubeconfig) | Out-Null
    & $kind create cluster --name $cluster --config $config --kubeconfig $kubeconfig --wait 120s
    if ($LASTEXITCODE -ne 0) { throw "kind could not create '$cluster'." }

    if ($Offline) {
        & (Join-Path $PSScriptRoot 'Set-OfflineNodeIsolation.ps1')
    }
}
finally {
    $env:DOCKER_CONTEXT = $previousContext
    $env:KIND_EXPERIMENTAL_PROVIDER = $previousProvider
    $env:KIND_EXPERIMENTAL_DOCKER_NETWORK = $previousNetwork
}
