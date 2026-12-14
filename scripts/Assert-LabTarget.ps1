param(
    [string] $Kubeconfig,
    [switch] $Offline
)

$ErrorActionPreference = 'Stop'
$expectedContext = 'kind-cluster-observatory'
$filename = 'kubeconfig'
if ($Offline) {
    $expectedContext = 'kind-cluster-observatory-offline'
    $filename = 'kubeconfig-offline'
}
if (-not $Kubeconfig) {
    $Kubeconfig = Join-Path (Split-Path -Parent $PSScriptRoot) ".local/$filename"
}

if (-not (Test-Path -LiteralPath $Kubeconfig -PathType Leaf)) {
    throw "Lab kubeconfig not found: $Kubeconfig"
}

# Read the file offline. Do not fetch credentials or make a request to its server.
$configJson = kubectl --kubeconfig $Kubeconfig config view -o json
if ($LASTEXITCODE -ne 0) { throw "Could not read lab kubeconfig: $Kubeconfig" }
$config = ($configJson -join "`n") | ConvertFrom-Json

if ($config.'current-context' -cne $expectedContext) {
    throw "Expected context '$expectedContext'; found '$($config.'current-context')'."
}

$context = $config.contexts | Where-Object name -CEQ $expectedContext
$cluster = $config.clusters | Where-Object name -CEQ $expectedContext
if ($context.context.cluster -cne $expectedContext -or
    $cluster.cluster.server -cnotmatch '^https://127\.0\.0\.1:[0-9]+$') {
    throw "Context '$expectedContext' must reference its own cluster and a loopback HTTPS API server."
}

# Callers still pass both values explicitly to every kubectl operation.
[pscustomobject]@{
    Kubeconfig = (Resolve-Path -LiteralPath $Kubeconfig).Path
    Context = $expectedContext
}
