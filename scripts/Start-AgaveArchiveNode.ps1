<#
.SYNOPSIS
Start an Agave archive node (full history, no voting).

.DESCRIPTION
Starts an Agave node as an archive node that stores complete transaction history.
This node does NOT vote and enables full RPC transaction history. It keeps all
ledger data without limit, making it useful for block explorers and data services.

.PARAMETER LedgerDir
Ledger directory. Default: ./ledger

.PARAMETER KeysDir
Directory containing keypairs. Default: ./keys

.PARAMETER RpcPort
JSON RPC port. Default: 8899

.PARAMETER Entrypoint
Gossip entrypoint(s). Repeatable.

.PARAMETER Cluster
Cluster to connect to: mainnet-beta, testnet, devnet.

.PARAMETER KnownValidator
Known validator identity pubkey(s). Repeatable.

.PARAMETER NoLimitLedgerSize
Do NOT limit ledger size (archive full history).

.PARAMETER NoSnapshot
Disable snapshot generation.

.PARAMETER LogFile
Log file path.

.PARAMETER ExtraArgs
Additional raw arguments passed through to agave-validator.

.EXAMPLE
.\Start-AgaveArchiveNode.ps1 -Cluster mainnet-beta

.EXAMPLE
.\Start-AgaveArchiveNode.ps1 -Cluster devnet -RpcPort 8899 -NoLimitLedgerSize
#>
param(
    [string]$LedgerDir,
    [string]$KeysDir,
    [int]$RpcPort = 8899,
    [string[]]$Entrypoint,
    [string]$Cluster,
    [string[]]$KnownValidator,
    [switch]$NoLimitLedgerSize,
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

Write-Host "=== Agave Archive Node Startup ===" -ForegroundColor Cyan
Write-Host "Cluster:      $Cluster" -ForegroundColor Cyan
Write-Host "Ledger:       $LedgerDir" -ForegroundColor Cyan
Write-Host "RPC port:     $RpcPort" -ForegroundColor Cyan
Write-Host "Identity:     $identityKeypair" -ForegroundColor Cyan
if ($NoLimitLedgerSize) {
    Write-Host "Ledger limit: NONE (archive mode)" -ForegroundColor Magenta
} else {
    Write-Host "Ledger limit: 500 GB (default)" -ForegroundColor Yellow
}

# Create required directories
@($LedgerDir, (Split-Path $LedgerDir -Parent), "$LedgerDir/accounts") | ForEach-Object {
    if ($_ -and -not (Test-Path -LiteralPath $_)) {
        New-Item -ItemType Directory -Path $_ -Force | Out-Null
    }
}

$argsList = @()

# Identity
$argsList += "--identity", $identityKeypair
$argsList += "--no-voting"

# Ledger
$argsList += "--ledger", $LedgerDir

# RPC
$argsList += "--rpc-port", $RpcPort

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

# Full transaction history (archive node)
$argsList += "--enable-rpc-transaction-history"

# Account indexes for archive queries
$argsList += "--account-index", "program-id"
$argsList += "--account-index", "spl-token-mint"
$argsList += "--account-index", "spl-token-owner"

# Ledger size - archive mode keeps everything
if (-not $NoLimitLedgerSize) {
    $argsList += "--limit-ledger-size"
}

# Snapshots
if ($NoSnapshot) {
    $argsList += "--no-snapshots"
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
    $LogFile = "$logDir/agave-archive-node-$(Get-Date -Format 'yyyyMMdd-HHmmss').log"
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
Write-Host "WARNING: Archive node requires significant disk space!" -ForegroundColor Magenta
Write-Host ""
Write-Host "Starting archive node... (press Ctrl+C to stop)" -ForegroundColor Green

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
    Write-Host "Archive node stopped with exit code: $LASTEXITCODE" -ForegroundColor Red
}
