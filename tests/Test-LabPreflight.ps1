$ErrorActionPreference = 'Stop'

$project = Split-Path -Parent $PSScriptRoot
$preflight = Join-Path $project 'scripts/Assert-LabTarget.ps1'
$scratch = Join-Path $project '.local'
$fixture = Join-Path $scratch "preflight-$([guid]::NewGuid()).json"

function Assert-Rejected {
    param([string] $Path, [string] $MessagePrefix, [switch] $Offline)

    try {
        & $preflight -Kubeconfig $Path -Offline:$Offline | Out-Null
    }
    catch {
        if ($_.Exception.Message.StartsWith($MessagePrefix)) {
            Write-Output "PASS: $MessagePrefix"
            return
        }
        throw
    }
    throw "Expected the preflight to reject '$Path' with '$MessagePrefix'."
}

Assert-Rejected -Path $fixture -MessagePrefix 'Lab kubeconfig not found:'

New-Item -ItemType Directory -Force -Path $scratch | Out-Null
try {
    $config = @{
        apiVersion = 'v1'
        kind = 'Config'
        'current-context' = 'other-cluster'
        contexts = @(
            @{ name = 'other-cluster'; context = @{ cluster = 'kind-cluster-observatory' } }
        )
        clusters = @(
            @{ name = 'kind-cluster-observatory'; cluster = @{ server = 'https://example.invalid:6443' } }
        )
    }
    $config | ConvertTo-Json -Depth 6 | Set-Content -LiteralPath $fixture -Encoding utf8
    Assert-Rejected -Path $fixture -MessagePrefix "Expected context 'kind-cluster-observatory';"

    $config['current-context'] = 'kind-cluster-observatory'
    $config.contexts[0].name = 'kind-cluster-observatory'
    $config | ConvertTo-Json -Depth 6 | Set-Content -LiteralPath $fixture -Encoding utf8
    Assert-Rejected -Path $fixture -MessagePrefix "Context 'kind-cluster-observatory' must reference"

    $config.clusters[0].cluster.server = 'https://127.0.0.1:6443'
    $config | ConvertTo-Json -Depth 6 | Set-Content -LiteralPath $fixture -Encoding utf8
    Assert-Rejected -Path $fixture -MessagePrefix "Expected context 'kind-cluster-observatory-offline';" -Offline
}
finally {
    if (Test-Path -LiteralPath $fixture -PathType Leaf) {
        Remove-Item -LiteralPath $fixture
    }
}
