param(
    [ValidateRange(1, 65535)][int] $Port = 18080,
    [switch] $Offline
)

$ErrorActionPreference = 'Stop'
$project = Split-Path -Parent $PSScriptRoot
$lab = & (Join-Path $project 'scripts/Assert-LabTarget.ps1') -Offline:$Offline
$target = @('--kubeconfig', $lab.Kubeconfig, '--context', $lab.Context)
$demo = 'observatory-demo'

function Get-LabList {
    param([string] $Resource, [string[]] $Scope)
    $json = kubectl @target @Scope get $Resource -o json --request-timeout=10s
    if ($LASTEXITCODE -ne 0) { throw "Could not read $Resource from the lab." }
    ($json -join "`n" | ConvertFrom-Json).items
}

function Assert-Equal {
    param($Expected, $Actual, [string] $Label)
    if ($null -eq $Actual -or $Expected -cne $Actual) {
        throw "${Label}: expected '$Expected', got '$Actual'."
    }
}

$dashboard = Invoke-RestMethod -Uri "http://127.0.0.1:$Port/api/snapshot" -TimeoutSec 15
Assert-Equal 'current' $dashboard.state 'Snapshot state'
$snapshot = $dashboard.snapshot
Assert-Equal $demo $snapshot.namespace 'Dashboard namespace'
if (-not $snapshot.observedAt) { throw 'Snapshot timestamp is missing.' }
[void][DateTimeOffset]$snapshot.observedAt

$scope = @('-n', $demo)
$live = @{
    nodes = @(Get-LabList nodes)
    deployments = @(Get-LabList deployments $scope)
    replicaSets = @(Get-LabList replicasets $scope)
    pods = @(Get-LabList pods $scope)
    services = @(Get-LabList services $scope)
}

foreach ($kind in $live.Keys) {
    if ($live[$kind].Count -eq 0) { throw "Expected a non-empty fixture for $kind." }
    $expectedNames = ($live[$kind].metadata.name | Sort-Object) -join ','
    $actualNames = ($snapshot.$kind.name | Sort-Object) -join ','
    Assert-Equal $expectedNames $actualNames "$kind names"
}

$node = $live.nodes[0]
$deployment = $live.deployments | Where-Object { $_.metadata.name -ceq 'sample' }
$pod = $live.pods[0]
$service = $live.services | Where-Object { $_.metadata.name -ceq 'sample' }

$uiNode = $snapshot.nodes | Where-Object name -CEQ $node.metadata.name
$uiDeployment = $snapshot.deployments | Where-Object name -CEQ 'sample'
$uiPod = $snapshot.pods | Where-Object name -CEQ $pod.metadata.name
$uiService = $snapshot.services | Where-Object name -CEQ 'sample'

Assert-Equal ($node.status.conditions | Where-Object type -CEQ 'Ready').status $uiNode.ready 'Node Ready'
Assert-Equal $deployment.spec.replicas $uiDeployment.desired 'Deployment desired replicas'
Assert-Equal $deployment.status.updatedReplicas $uiDeployment.updated 'Deployment updated replicas'
Assert-Equal $deployment.status.readyReplicas $uiDeployment.ready 'Deployment ready replicas'
Assert-Equal $deployment.status.availableReplicas $uiDeployment.available 'Deployment available replicas'
Assert-Equal $pod.metadata.uid $uiPod.uid 'Pod UID'
Assert-Equal $pod.status.phase $uiPod.phase 'Pod phase'
Assert-Equal $service.spec.type $uiService.type 'Service type'
Assert-Equal $service.spec.ports[0].port $uiService.ports[0].port 'Service port'
Write-Output 'PASS: All five resource lists, timestamp, and representative fields match Kubernetes.'

$identity = @(
    '--as=system:serviceaccount:observatory:observatory'
    '--as-group=system:serviceaccounts'
    '--as-group=system:serviceaccounts:observatory'
    '--as-group=system:authenticated'
)

function Assert-Authorization {
    param([string] $Expected, [string] $Verb, [string] $Resource, [string[]] $Scope)
    $answer = kubectl @target @identity auth can-i $Verb $Resource @Scope --request-timeout=10s
    $expectedExit = [int]($Expected -eq 'no')
    if ($LASTEXITCODE -ne $expectedExit) {
        throw "Unexpected exit code $LASTEXITCODE for 'auth can-i $Verb $Resource $Scope'."
    }
    Assert-Equal $Expected $answer "Authorization ($Verb $Resource $Scope)"
}

Assert-Authorization yes list nodes
foreach ($resource in 'deployments', 'replicasets', 'pods', 'services') {
    Assert-Authorization yes list $resource $scope
    Assert-Authorization no list $resource @('-n', 'observatory')
    Assert-Authorization no list $resource @('--all-namespaces')
}
foreach ($verb in 'get', 'list') {
    Assert-Authorization no $verb secrets $scope
}
foreach ($verb in 'create', 'patch', 'update', 'delete') {
    Assert-Authorization no $verb deployments $scope
}
Write-Output 'PASS: Observer can list only the required resource scopes and cannot read Secrets or write Deployments.'
