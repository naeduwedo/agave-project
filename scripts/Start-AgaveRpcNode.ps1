<#
.SYNOPSIS
Start an Agave RPC node (non-voting, full RPC capabilities).

.DESCRIPTION
Starts an Agave node configured as an RPC endpoint. This node does NOT vote
but provides full RPC services including transaction history, account indexing,
and websocket subscriptions. Ideal for dApp backends and block explorers.

.PARAMETER LedgerDir
Ledger directory. Default: ./ledger

.PARAMETER KeysDir
Directory containing keypairs. Default: ./keys

.PARAMETER RpcPort
JSON RPC port. Default: 8899

.PARAMETER RpcBindAddress
RPC bind address. Default: 0.0.0.0

.PARAMETER WebsocketPort
WebSocket port (defaults to RPC port + 1).

.PARAMETER Entrypoint
Gossip entrypoint(s). Repeatable.

.PARAMETER Cluster
Cluster to connect to: mainnet-beta, testnet, devnet.

.PARAMETER KnownValidator
Known validator identity pubkey(s). Repeatable.

.PARAMETER EnableRpcTransactionHistory
Enable full transaction history (requires more disk).

.PARAMETER AccountIndex
Account indexing method(s): program-id, spl-token-mint, spl-token-owner.

.PARAMETER FullRpcAPI
Enable full RPC API (includes all account indexes and transaction history).

.PARAMETER LimitLedgerSize
Limit ledger disk usage.

.PARAMETER NoSnapshot
Disable snapshot generation.

.PARAMETER LogFile
Log file path.

.PARAMETER ExtraArgs
Additional raw arguments passed through to agave-validator.

.EXAMPLE
.\Start-AgaveRpcNode.ps1 -Cluster mainnet-beta -FullRpcAPI

.EXAMPLE
.\Start-AgaveRpcNode.ps1 -Cluster devnet -RpcPort 8899 -EnableRpcTransactionHistory -AccountIndex program-id,spl-token-owner
#>
param(
    [string]$LedgerDir,
    [string]$KeysDir,
    [int]$RpcPort = 8899,
    [string]$RpcBindAddress = "0.0.0.0",
    [int]$WebsocketPort,
    [string[]]$Entrypoint,
    [string]$Cluster,
    [string[]]$KnownValidator,
    [switch]$EnableRpcTransactionHistory,
    [string[]]$AccountIndex,
    [switch]$FullRpcAPI,
    [switch]$LimitLedgerSize = $true,
    [switch]$NoSnapshot,
    [string]$LogFile,
    [string]$ExtraArgs
)

$ErrorActionPreference = "Stop"
. "$PSScriptRoot/Agave-Config.ps1"

if (-not $LedgerDir) { $LedgerDir = $script:DefaultLedgerDir }
if (-not $KeysDir) { $KeysDir = $script:DefaultKeysDir }
if (-not $Cluster) { $Cluster = $script:DefaultCluster }

$identityKeypair = "$KeysDir/validator-keypair.json"
$entrypoints = if ($Entrypoint) { $Entrypoint } else { Get-Entrypoint $Cluster }
$knownValidators = if ($KnownValidator) { $KnownValidator } else { Get-KnownValidators $Cluster }

if (-not (Test-Path -LiteralPath $identityKeypair)) {
    Write-Host "[INFO] No identity keypair found. Creating one..." -ForegroundColor Yellow
    $null = . "$PSScriptRoot/New-AgaveKeys.ps1" -KeysDir $KeysDir -OnlyIdentity -Force
}

if ($FullRpcAPI) {
    $EnableRpcTransactionHistory = $true
    if (-not $AccountIndex) {
        $AccountIndex = @("program-id", "spl-token-mint", "spl-token-owner")
    }
}

if (-not $WebsocketPort) {
    $WebsocketPort = $RpcPort + 1
}

Write-Host "=== Agave RPC Node Startup ===" -ForegroundColor Cyan
Write-Host "Cluster:      $Cluster" -ForegroundColor Cyan
Write-Host "Ledger:       $LedgerDir" -ForegroundColor Cyan
Write-Host "RPC port:     $RpcPort" -ForegroundColor Cyan
Write-Host "WS port:      $WebsocketPort" -ForegroundColor Cyan
Write-Host "Identity:     $identityKeypair" -ForegroundColor Cyan

# Create required directories
@($LedgerDir, (Split-Path $LedgerDir -Parent), "$LedgerDir/accounts") | ForEach-Object {
    if ($_ -and -not (Test-Path -LiteralPath $_)) {
        New-Item -ItemType Directory -Path $_ -Force | Out-Null
    }
}

$argsList = @()

# Identity (required but no voting)
$argsList += "--identity", $identityKeypair
$argsList += "--no-voting"

# Ledger
$argsList += "--ledger", $LedgerDir

# RPC
$argsList += "--rpc-port", $RpcPort
$argsList += "--private-rpc"  # keep RPC private (don't advertise in gossip)

# Network
$argsList += "--dynamic-port-range", "8002-8099"

# Entrypoints
foreach ($ep in $entrypoints) {
    $argsList += "--entrypoint", $ep
}

# Known validators
foreach ($kv in $knownValidators) {
    $argsList += "--known-validator", $kv
}

# Snapshots
if ($NoSnapshot) {
    $argsList += "--no-snapshots"
}

# Ledger size limit
if ($LimitLedgerSize) {
    $argsList += "--limit-ledger-size"
}

# Transaction history
if ($EnableRpcTransactionHistory) {
    $argsList += "--enable-rpc-transaction-history"
}

# Account indexes
foreach ($idx in $AccountIndex) {
    $argsList += "--account-index", $idx
}

# Expected genesis hash
$gh = Get-GenesisHash $Cluster
if ($gh) {
    $argsList += "--expected-genesis-hash", $gh
}

# Log file
if (-not $LogFile) {
    $logDir = $script:DefaultLogsDir
    if (-not (Test-Path -LiteralPath $logDir)) {
        New-Item -ItemType Directory -Path $logDir -Force | Out-Null
    }
    $LogFile = "$logDir/agave-rpc-node-$(Get-Date -Format 'yyyyMMdd-HHmmss').log"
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
Write-Host "Starting RPC node... (press Ctrl+C to stop)" -ForegroundColor Green

if ($script:BuildType -eq "cargo") {
    $cargoArgs = @("run", "--bin", "agave-validator", "--release", "--") + $argsList
    & cargo $cargoArgs 2>&1
} else {
    $validatorBin = Get-BinaryPath "agave-validator"
    if (-not (Test-Path -LiteralPath $validatorBin)) {
        Write-Error "Binary not found: $validatorBin"
        exit 1
    }
    & $validatorBin $argsList 2>&1
}

if ($LASTEXITCODE -ne 0) {
    Write-Host ""
    Write-Host "RPC node stopped with exit code: $LASTEXITCODE" -ForegroundColor Red
}
