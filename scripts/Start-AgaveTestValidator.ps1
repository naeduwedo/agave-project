<#
.SYNOPSIS
Start a local Agave test validator for development.

.DESCRIPTION
Starts a single-node Solana test validator on localhost for development and testing.
Supports cloning accounts/programs from a cluster, warping to a specific slot,
and loading custom programs.

.PARAMETER LedgerDir
Ledger directory. Default: ./test-ledger

.PARAMETER RpcPort
JSON RPC port. Default: 8899

.PARAMETER FaustPort
Faucet port. Default: 9900

.PARAMETER SlotsPerEpoch
Number of slots per epoch. Default: 32

.PARAMETER TickRate
Tick rate in ms. Default: auto (based on hashes-per-tick)

.PARAMETER WarpSlot
Warp the validator to a specific slot number.

.PARAMETER CloneAccount
Clone accounts from a cluster (format: ADDRESS or ADDRESS:SLOT).

.PARAMETER CloneProgram
Clone program from a cluster (format: ADDRESS).

.PARAMETER BpfProgram
Load a BPF/SBF program (format: ADDRESS PROGRAM.SO).

.PARAMETER DeactivateFeature
Deactivate a feature by pubkey.

.PARAMETER GenesisHash
Expected genesis hash for cloning.

.PARAMETER Url
Cluster URL to clone accounts/programs from.

.PARAMETER NoFaucet
Disable the faucet.

.PARAMETER LogFile
Log file path.

.PARAMETER ExtraArgs
Additional raw arguments passed through to solana-test-validator.

.EXAMPLE
.\Start-AgaveTestValidator.ps1

.EXAMPLE
.\Start-AgaveTestValidator.ps1 -SlotsPerEpoch 64 -RpcPort 8899

.EXAMPLE
.\Start-AgaveTestValidator.ps1 -CloneAccount 4fUN4NskwGFJ9fBQRFWGMfmGZqKcwbe1gpWhe3UaygZt -Url https://api.devnet.solana.com
#>
param(
    [string]$LedgerDir = "./test-ledger",
    [int]$RpcPort = 8899,
    [int]$FaustPort = 9900,
    [int]$SlotsPerEpoch = 32,
    [string]$TickRate,
    [int]$WarpSlot,
    [string[]]$CloneAccount,
    [string[]]$CloneProgram,
    [string[]]$BpfProgram,
    [string[]]$DeactivateFeature,
    [string]$GenesisHash,
    [string]$Url,
    [switch]$NoFaucet,
    [string]$LogFile,
    [string]$ExtraArgs
)

$ErrorActionPreference = "Stop"
. "$PSScriptRoot/Agave-Config.ps1"

Write-Host "=== Agave Test Validator ===" -ForegroundColor Cyan
Write-Host "Ledger:     $LedgerDir" -ForegroundColor Cyan
Write-Host "RPC port:   $RpcPort" -ForegroundColor Cyan
Write-Host "Epoch:      $SlotsPerEpoch slots" -ForegroundColor Cyan

# Create directories
$parentDir = Split-Path $LedgerDir -Parent
if ($parentDir -and -not (Test-Path -LiteralPath $parentDir)) {
    New-Item -ItemType Directory -Path $parentDir -Force | Out-Null
}

$argsList = @()

# Ledger
$argsList += "--ledger", $LedgerDir

# RPC
$argsList += "--rpc-port", $RpcPort

# Epoch
$argsList += "--slots-per-epoch", $SlotsPerEpoch

# Faucet
if ($NoFaucet) {
    $argsList += "--no-faucet"
} else {
    $argsList += "--faucet-port", $FaustPort
}

# Tick rate
if ($TickRate) {
    $argsList += "--tick-rate", $TickRate
}

# Warp
if ($WarpSlot) {
    $argsList += "--warp-slot", $WarpSlot
}

# Clone accounts
foreach ($ca in $CloneAccount) {
    $argsList += "--clone-account", $ca
}

# Clone programs
foreach ($cp in $CloneProgram) {
    $argsList += "--clone-program", $cp
}

# BPF programs
foreach ($bp in $BpfProgram) {
    $parts = $bp.Split(" ", 2)
    $argsList += "--bpf-program", $parts[0], $parts[1]
}

# Deactivate features
foreach ($df in $DeactivateFeature) {
    $argsList += "--deactivate-feature", $df
}

# URL for cloning
if ($Url) {
    $argsList += "--url", $Url
}

# Genesis hash
if ($GenesisHash) {
    $argsList += "--genesis-hash", $GenesisHash
}

# Log file
if ($LogFile) {
    $argsList += "--log", $LogFile
} else {
    $argsList += "--log", "-"
}

# Extra args
if ($ExtraArgs) {
    $argsList += $ExtraArgs.Split(" ", [StringSplitOptions]::RemoveEmptyEntries)
}

Write-Host ""
Write-Host "=== Command ===" -ForegroundColor Cyan
if ($script:BuildType -eq "cargo") {
    $fullCmd = "cargo run --bin solana-test-validator --release -- $($argsList -join ' ')"
} else {
    $testValidatorBin = Get-BinaryPath "solana-test-validator"
    $fullCmd = "$testValidatorBin $($argsList -join ' ')"
}
Write-Host $fullCmd -ForegroundColor Gray
Write-Host ""
Write-Host "Starting test validator... (press Ctrl+C to stop)" -ForegroundColor Green
Write-Host ""
Write-Host "RPC endpoint: http://127.0.0.1:$RpcPort" -ForegroundColor Yellow
if (-not $NoFaucet) {
    Write-Host "Faucet:       http://127.0.0.1:$FaustPort" -ForegroundColor Yellow
}
Write-Host ""

if ($script:BuildType -eq "cargo") {
    $cargoArgs = @("run", "--bin", "solana-test-validator", "--release", "--") + $argsList
    & cargo $cargoArgs 2>&1
} else {
    $testValidatorBin = Get-BinaryPath "solana-test-validator"
    if (-not (Test-Path -LiteralPath $testValidatorBin)) {
        Write-Warning "solana-test-validator binary not found: $testValidatorBin"
        Write-Host "Falling back to agave-validator test-validator mode..." -ForegroundColor Yellow
        $testValidatorBin = Get-BinaryPath "agave-validator"
    }
    if (-not (Test-Path -LiteralPath $testValidatorBin)) {
        Write-Error "Binary not found. Build first: cargo build --release"
        exit 1
    }
    & $testValidatorBin $argsList 2>&1
}

if ($LASTEXITCODE -ne 0) {
    Write-Host ""
    Write-Host "Test validator stopped with exit code: $LASTEXITCODE" -ForegroundColor Red
}
