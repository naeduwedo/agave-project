<#
.SYNOPSIS
Start an Agave/Solana validator node (full voting validator).

.DESCRIPTION
Starts a full Agave validator that participates in consensus, validates transactions,
and can vote. This is the main node type for cluster participation.

.PARAMETER LedgerDir
Ledger directory. Default: ./ledger

.PARAMETER KeysDir
Directory containing keypairs. Default: ./keys

.PARAMETER RpcPort
JSON RPC port. Default: 8899

.PARAMETER GossipPort
Gossip port. Default: 8001

.PARAMETER DynamicPortRange
Dynamic port range. Default: 8002-8099

.PARAMETER Entrypoint
Gossip entrypoint(s). Repeatable. Default depends on cluster.

.PARAMETER Cluster
Cluster to connect to: mainnet-beta, testnet, devnet, or localhost.

.PARAMETER KnownValidator
Known validator identity pubkey(s). Repeatable.

.PARAMETER NoVoting
Start without voting (becomes a non-voting validator).

.PARAMETER LimitLedgerSize
Limit ledger disk usage. Default: true

.PARAMETER FullSnapshotInterval
Full snapshot interval in slots. Default: 200000

.PARAMETER IncrementalSnapshotInterval
Incremental snapshot interval in slots. Default: 4000

.PARAMETER EnableRpcTransactionHistory
Enable RPC transaction history (more disk space).

.PARAMETER AccountIndex
Enable account indexing. Can specify: program-id, spl-token-mint, spl-token-owner

.PARAMETER NoSnapshot
Disable snapshot generation.

.PARAMETER ExpectedGenesisHash
Require a specific genesis hash.

.PARAMETER ExpectedShredVersion
Require a specific shred version.

.PARAMETER NoPortCheck
Skip TCP/UDP port checks.

.PARAMETER PrivateRpc
Do not publish RPC port in gossip.

.PARAMETER LogFile
Log file path (use "-" for stderr). Default: logs/agave-validator-<date>.log

.PARAMETER ExtraArgs
Additional raw arguments passed through to agave-validator.

.EXAMPLE
.\Start-AgaveValidator.ps1 -Cluster devnet

.EXAMPLE
.\Start-AgaveValidator.ps1 -Cluster mainnet-beta -KnownValidator 7Np41oeYqPefeNQEHSyk1oETwjTtNwYKZvGxRjFgMwPG -LimitLedgerSize

.EXAMPLE
.\Start-AgaveValidator.ps1 -Cluster localhost -LedgerDir ./ledger -KeysDir ./keys
#>
param(
    [string]$LedgerDir,
    [string]$KeysDir,
    [int]$RpcPort = 8899,
    [int]$GossipPort = 8001,
    [string]$DynamicPortRange,
    [string[]]$Entrypoint,
    [string]$Cluster,
    [string[]]$KnownValidator,
    [switch]$NoVoting,
    [switch]$LimitLedgerSize = $true,
    [int]$FullSnapshotInterval,
    [int]$IncrementalSnapshotInterval,
    [switch]$EnableRpcTransactionHistory,
    [string[]]$AccountIndex,
    [switch]$NoSnapshot,
    [string]$ExpectedGenesisHash,
    [int]$ExpectedShredVersion,
    [switch]$NoPortCheck,
    [switch]$PrivateRpc,
    [string]$LogFile,
    [string]$ExtraArgs
)

$ErrorActionPreference = "Stop"
. "$PSScriptRoot/Agave-Config.ps1"

if (-not $LedgerDir) { $LedgerDir = $script:DefaultLedgerDir }
if (-not $KeysDir) { $KeysDir = $script:DefaultKeysDir }
if (-not $Cluster) { $Cluster = $script:DefaultCluster }
if (-not $DynamicPortRange) { $DynamicPortRange = "8002-8099" }

$identityKeypair = "$KeysDir/validator-keypair.json"
$voteKeypair = "$KeysDir/vote-account-keypair.json"

$entrypoints = if ($Entrypoint) { $Entrypoint } else { Get-Entrypoint $Cluster }
$knownValidators = if ($KnownValidator) { $KnownValidator } else { Get-KnownValidators $Cluster }

if (-not (Test-Path -LiteralPath $identityKeypair)) {
    Write-Error "Identity keypair not found: $identityKeypair"
    Write-Host "Generate keypairs first: .\scripts\New-AgaveKeys.ps1 -KeysDir $KeysDir"
    exit 1
}

if (-not (Test-Path -LiteralPath $voteKeypair)) {
    Write-Host "[WARN] Vote account keypair not found: $voteKeypair" -ForegroundColor Yellow
    Write-Host "       Validator will start without voting capability" -ForegroundColor Yellow
}

Write-Host "=== Agave Validator Startup ===" -ForegroundColor Cyan
Write-Host "Cluster:      $Cluster" -ForegroundColor Cyan
Write-Host "Ledger:       $LedgerDir" -ForegroundColor Cyan
Write-Host "RPC port:     $RpcPort" -ForegroundColor Cyan
Write-Host "Identity:     $identityKeypair" -ForegroundColor Cyan

# Create required directories
@($LedgerDir, (Split-Path $LedgerDir -Parent), "$LedgerDir/accounts") | ForEach-Object {
    if ($_ -and -not (Test-Path -LiteralPath $_)) {
        New-Item -ItemType Directory -Path $_ -Force | Out-Null
    }
}

# Build argument list
$argsList = @()

# Identity / Vote
$argsList += "--identity", $identityKeypair
if (Test-Path -LiteralPath $voteKeypair) {
    $argsList += "--vote-account", $voteKeypair
}

# Ledger
$argsList += "--ledger", $LedgerDir

# Network
$argsList += "--rpc-port", $RpcPort
$argsList += "--gossip-port", $GossipPort
$argsList += "--dynamic-port-range", $DynamicPortRange

# Entrypoints
foreach ($ep in $entrypoints) {
    $argsList += "--entrypoint", $ep
}

# Known validators
foreach ($kv in $knownValidators) {
    $argsList += "--known-validator", $kv
}

# Snapshot settings
if ($NoSnapshot) {
    $argsList += "--no-snapshots"
} else {
    if ($FullSnapshotInterval) {
        $argsList += "--full-snapshot-interval-slots", $FullSnapshotInterval
    }
    if ($IncrementalSnapshotInterval) {
        $argsList += "--incremental-snapshot-interval-slots", $IncrementalSnapshotInterval
    }
}

# Voting
if ($NoVoting) {
    $argsList += "--no-voting"
    Write-Host "[MODE] Non-voting validator (RPC/API node)" -ForegroundColor Yellow
} else {
    Write-Host "[MODE] Full voting validator" -ForegroundColor Green
}

# Ledger size limit
if ($LimitLedgerSize) {
    $argsList += "--limit-ledger-size"
}

# Transaction history
if ($EnableRpcTransactionHistory) {
    $argsList += "--enable-rpc-transaction-history"
}

# Account indexing
foreach ($idx in $AccountIndex) {
    $argsList += "--account-index", $idx
}

# Private RPC
if ($PrivateRpc) {
    $argsList += "--private-rpc"
}

# Expected genesis / shred version
if ($ExpectedGenesisHash) {
    $argsList += "--expected-genesis-hash", $ExpectedGenesisHash
} else {
    $gh = Get-GenesisHash $Cluster
    if ($gh) {
        $argsList += "--expected-genesis-hash", $gh
    }
}

if ($ExpectedShredVersion) {
    $argsList += "--expected-shred-version", $ExpectedShredVersion
}

# Port check
if ($NoPortCheck) {
    $argsList += "--no-port-check"
}

# Log file
if (-not $LogFile) {
    $logDir = $script:DefaultLogsDir
    if (-not (Test-Path -LiteralPath $logDir)) {
        New-Item -ItemType Directory -Path $logDir -Force | Out-Null
    }
    $LogFile = "$logDir/agave-validator-$(Get-Date -Format 'yyyyMMdd-HHmmss').log"
}
$argsList += "--log", $LogFile

# Extra args
if ($ExtraArgs) {
    $argsList += $ExtraArgs.Split(" ", [StringSplitOptions]::RemoveEmptyEntries)
}

Write-Host ""
Write-Host "=== Command ===" -ForegroundColor Cyan
if ($script:BuildType -eq "cargo") {
    $fullCmd = "cargo run --bin agave-validator --release -- $($argsList -join ' ')"
} else {
    $validatorBin = Get-BinaryPath "agave-validator"
    $fullCmd = "$validatorBin $($argsList -join ' ')"
}
Write-Host $fullCmd -ForegroundColor Gray
Write-Host ""
Write-Host "Log file: $LogFile" -ForegroundColor Yellow
Write-Host ""
Write-Host "Starting validator... (press Ctrl+C to stop)" -ForegroundColor Green
Write-Host ""

# Start the validator
if ($script:BuildType -eq "cargo") {
    $cargoArgs = @("run", "--bin", "agave-validator", "--release", "--") + $argsList
    & cargo $cargoArgs 2>&1
} else {
    $validatorBin = Get-BinaryPath "agave-validator"
    if (-not (Test-Path -LiteralPath $validatorBin)) {
        Write-Error "Binary not found: $validatorBin"
        Write-Host "Build first: cd $(Resolve-Path $script:AgaveProjectRoot) && cargo build --release" -ForegroundColor Yellow
        exit 1
    }
    & $validatorBin $argsList 2>&1
}

if ($LASTEXITCODE -ne 0) {
    Write-Host ""
    Write-Host "Validator stopped with exit code: $LASTEXITCODE" -ForegroundColor Red
    Write-Host "Check log file for details: $LogFile" -ForegroundColor Yellow
}
