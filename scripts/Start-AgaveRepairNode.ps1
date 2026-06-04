<#
.SYNOPSIS
Start an Agave restricted repair-only node (minimal exposure).

.DESCRIPTION
Starts an Agave node in restricted repair-only mode. This node does NOT publish
Gossip, TPU, TVU, or Repair Service ports. It operates with minimal exposure to
the cluster, useful for:
- Private snapshot/ledger serving
- Behind-firewall data access
- Minimal attack surface node

.PARAMETER LedgerDir
Ledger directory. Default: ./ledger

.PARAMETER KeysDir
Directory containing keypairs. Default: ./keys

.PARAMETER Entrypoint
Gossip entrypoint(s). Repeatable.

.PARAMETER Cluster
Cluster to connect to: mainnet-beta, testnet, devnet, localhost.

.PARAMETER KnownValidator
Known validator identity pubkey(s). Repeatable.

.PARAMETER RpcPort
JSON RPC port (optional). Default: 8899

.PARAMETER LimitLedgerSize
Limit ledger disk usage.

.PARAMETER LogFile
Log file path.

.PARAMETER ExtraArgs
Additional raw arguments passed through to agave-validator.

.EXAMPLE
.\Start-AgaveRepairNode.ps1 -Cluster mainnet-beta

.EXAMPLE
.\Start-AgaveRepairNode.ps1 -Cluster devnet -RpcPort 8899
#>
param(
    [string]$LedgerDir,
    [string]$KeysDir,
    [string[]]$Entrypoint,
    [string]$Cluster,
    [string[]]$KnownValidator,
    [int]$RpcPort = 8899,
    [switch]$LimitLedgerSize = $true,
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

Write-Host "=== Agave Restricted Repair-Only Node ===" -ForegroundColor Cyan
Write-Host "Cluster:      $Cluster" -ForegroundColor Cyan
Write-Host "Ledger:       $LedgerDir" -ForegroundColor Cyan
Write-Host "Identity:     $identityKeypair" -ForegroundColor Cyan
Write-Host ""
Write-Host "This node will run with:" -ForegroundColor Yellow
Write-Host "  - No voting (implicit)" -ForegroundColor Yellow
Write-Host "  - No gossip port published" -ForegroundColor Yellow
Write-Host "  - No TPU/TVU/Repair ports published" -ForegroundColor Yellow
Write-Host "  - Minimal cluster exposure" -ForegroundColor Yellow
Write-Host ""

# Create required directories
@($LedgerDir, (Split-Path $LedgerDir -Parent), "$LedgerDir/accounts") | ForEach-Object {
    if ($_ -and -not (Test-Path -LiteralPath $_)) {
        New-Item -ItemType Directory -Path $_ -Force | Out-Null
    }
}

$argsList = @()

# Identity
$argsList += "--identity", $identityKeypair

# Restricted repair-only mode (implies --no-voting)
$argsList += "--restricted-repair-only-mode"

# Ledger
$argsList += "--ledger", $LedgerDir

# RPC (optional, for monitoring)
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

# Ledger size limit
if ($LimitLedgerSize) {
    $argsList += "--limit-ledger-size"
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
    $LogFile = "$logDir/agave-repair-node-$(Get-Date -Format 'yyyyMMdd-HHmmss').log"
}
$argsList += "--log", $LogFile

# Extra args
if ($ExtraArgs) {
    $argsList += $ExtraArgs.Split(" ", [StringSplitOptions]::RemoveEmptyEntries)
}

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
Write-Host "Starting repair-only node... (press Ctrl+C to stop)" -ForegroundColor Green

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
    Write-Host "Repair node stopped with exit code: $LASTEXITCODE" -ForegroundColor Red
}
