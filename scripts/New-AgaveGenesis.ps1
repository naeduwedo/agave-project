<#
.SYNOPSIS
Create Agave/Solana genesis configuration for a new cluster.

.DESCRIPTION
Walks through the steps to create a genesis configuration for launching a
private Agave/Solana cluster. Requires keypairs to be generated first.

.PARAMETER LedgerDir
Directory for the ledger. Default: ./ledger

.PARAMETER KeysDir
Directory containing keypairs. Default: ./keys

.PARAMETER ClusterType
Cluster type: development, devnet, testnet, mainnet-beta. Default: development

.PARAMETER SlotsPerEpoch
Number of slots per epoch. Development default: 32

.PARAMETER FaucetLamports
Lamports to assign to the faucet. Default: 5000000000000000 (500万 SOL)

.PARAMETER ValidatorLamports
Lamports for bootstrap validator identity. Default: 500000000000

.PARAMETER ValidatorStakeLamports
Lamports for bootstrap validator stake. Default: 500000000

.PARAMETER TicksPerSlot
Number of ticks per slot. Default: 8

.PARAMETER HashesPerTick
Hashes per tick (or auto/sleep). Default: auto

.PARAMETER TargetTickDuration
Target tick duration in milliseconds. Default: 400

.PARAMETER OutputGenesisFile
Optional path to save genesis arguments for reuse.

.EXAMPLE
.\New-AgaveGenesis.ps1 -ClusterType development

.EXAMPLE
.\New-AgaveGenesis.ps1 -ClusterType development -SlotsPerEpoch 32 -FaucetLamports 5000000000000000
#>
param(
    [string]$LedgerDir,
    [string]$KeysDir,
    [string]$ClusterType = "development",
    [int]$SlotsPerEpoch,
    [long]$FaucetLamports,
    [long]$ValidatorLamports,
    [long]$ValidatorStakeLamports,
    [int]$TicksPerSlot = 8,
    [string]$HashesPerTick = "auto",
    [int]$TargetTickDuration = 400,
    [string]$OutputGenesisFile
)

$ErrorActionPreference = "Stop"
. "$PSScriptRoot/Agave-Config.ps1"

if (-not $LedgerDir) { $LedgerDir = $script:DefaultLedgerDir }
if (-not $KeysDir) { $KeysDir = $script:DefaultKeysDir }

if (-not $SlotsPerEpoch) {
    $SlotsPerEpoch = if ($ClusterType -eq "development") { 32 } else { 432000 }
}
if (-not $FaucetLamports) { $FaucetLamports = 5000000000000000 }
if (-not $ValidatorLamports) { $ValidatorLamports = 500000000000 }
if (-not $ValidatorStakeLamports) { $ValidatorStakeLamports = 500000000 }

$identityKeypair = "$KeysDir/validator-keypair.json"
$voteKeypair = "$KeysDir/vote-account-keypair.json"
$stakeKeypair = "$KeysDir/stake-account-keypair.json"
$faucetKeypair = "$KeysDir/faucet-keypair.json"

Write-Host "=== Agave Genesis Creation ===" -ForegroundColor Cyan
Write-Host "Cluster type: $ClusterType" -ForegroundColor Cyan
Write-Host "Ledger path:  $LedgerDir" -ForegroundColor Cyan
Write-Host ""

# Step 1: Verify keypairs exist
Write-Host "Step 1: Checking required keypairs..." -ForegroundColor Yellow
$requiredKeys = @($identityKeypair, $voteKeypair, $stakeKeypair)
$allExist = $true
foreach ($kp in $requiredKeys) {
    if (-not (Test-Path -LiteralPath $kp)) {
        Write-Host "  [MISSING] $kp" -ForegroundColor Red
        $allExist = $false
    } else {
        Write-Host "  [OK] $kp" -ForegroundColor Green
    }
}
if (-not $allExist) {
    Write-Host ""
    Write-Host "Please generate keypairs first using: .\scripts\New-AgaveKeys.ps1" -ForegroundColor Red
    exit 1
}

# Check faucet keypair
if (-not (Test-Path -LiteralPath $faucetKeypair)) {
    Write-Host "  [MISSING] Faucet keypair not found, generating..." -ForegroundColor Yellow
    $solanaKeygen = Get-BinaryName "solana-keygen"
    if ($script:BuildType -eq "cargo") {
        & cargo run --bin solana-keygen -- new --no-passphrase --force -o "$faucetKeypair" 2>&1 | Out-Null
    } else {
        & $solanaKeygen new --no-passphrase --force -o "$faucetKeypair" 2>&1 | Out-Null
    }
    Write-Host "  [CREATED] $faucetKeypair" -ForegroundColor Green
}

# Step 2: Extract pubkeys
Write-Host ""
Write-Host "Step 2: Extracting public keys..." -ForegroundColor Yellow

$solanaKeygen = Get-BinaryName "solana-keygen"
$identityPubkey = if ($script:BuildType -eq "cargo") {
    & cargo run --bin solana-keygen -- pubkey "$identityKeypair" 2>$null
} else {
    & $solanaKeygen pubkey "$identityKeypair" 2>$null
}
$votePubkey = if ($script:BuildType -eq "cargo") {
    & cargo run --bin solana-keygen -- pubkey "$voteKeypair" 2>$null
} else {
    & $solanaKeygen pubkey "$voteKeypair" 2>$null
}
$stakePubkey = if ($script:BuildType -eq "cargo") {
    & cargo run --bin solana-keygen -- pubkey "$stakeKeypair" 2>$null
} else {
    & $solanaKeygen pubkey "$stakeKeypair" 2>$null
}
$faucetPubkey = if ($script:BuildType -eq "cargo") {
    & cargo run --bin solana-keygen -- pubkey "$faucetKeypair" 2>$null
} else {
    & $solanaKeygen pubkey "$faucetKeypair" 2>$null
}

Write-Host "  Identity: $identityPubkey"
Write-Host "  Vote:     $votePubkey"
Write-Host "  Stake:    $stakePubkey"
Write-Host "  Faucet:   $faucetPubkey"

# Step 3: Build genesis command
Write-Host ""
Write-Host "Step 3: Creating genesis..." -ForegroundColor Yellow

$genesisArgs = @(
    "--ledger", $LedgerDir,
    "--cluster-type", $ClusterType,
    "--bootstrap-validator", $identityPubkey, $votePubkey, $stakePubkey,
    "--bootstrap-validator-lamports", $ValidatorLamports,
    "--bootstrap-validator-stake-lamports", $ValidatorStakeLamports,
    "--faucet-pubkey", $faucetKeypair,
    "--faucet-lamports", $FaucetLamports,
    "--ticks-per-slot", $TicksPerSlot,
    "--hashes-per-tick", $HashesPerTick,
    "--target-tick-duration", $TargetTickDuration,
    "--slots-per-epoch", $SlotsPerEpoch
)

if ($ClusterType -eq "development") {
    $genesisArgs += "--enable-warmup-epochs"
}

if ($OutputGenesisFile) {
    Write-Host ""
    Write-Host "Step 4: Saving genesis arguments to $OutputGenesisFile" -ForegroundColor Yellow
    $genesisArgs | Out-File -FilePath $OutputGenesisFile -Encoding utf8
}

# Execute genesis creation
if ($script:BuildType -eq "cargo") {
    & cargo run --bin solana-genesis -- $genesisArgs 2>&1
} else {
    $solanaGenesis = Get-BinaryPath "solana-genesis"
    if (-not (Test-Path -LiteralPath $solanaGenesis)) {
        Write-Error "Binary not found: $solanaGenesis. Build first with 'cargo build --release' or set AGAVE_BUILD_TYPE=cargo"
        exit 1
    }
    & $solanaGenesis $genesisArgs 2>&1
}

if ($LASTEXITCODE -eq 0) {
    Write-Host ""
    Write-Host "=== Genesis Created Successfully ===" -ForegroundColor Green
    Write-Host "Ledger path: $LedgerDir" -ForegroundColor Green
    Write-Host ""
    Write-Host "Next steps:" -ForegroundColor Cyan
    Write-Host "  1. Start the bootstrap validator:" -ForegroundColor White
    Write-Host "     .\scripts\Start-AgaveValidator.ps1 -LedgerDir $LedgerDir -KeysDir $KeysDir" -ForegroundColor Gray
    Write-Host "  2. Configure the Solana CLI:" -ForegroundColor White
    Write-Host "     solana config set --keypair $identityKeypair --url http://127.0.0.1:8899" -ForegroundColor Gray
    Write-Host "  3. View validator info:" -ForegroundColor White
    Write-Host "     solana validators" -ForegroundColor Gray
} else {
    Write-Error "Genesis creation failed"
    exit 1
}
