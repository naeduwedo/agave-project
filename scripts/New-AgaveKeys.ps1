<#
.SYNOPSIS
Generate keypairs for Agave/Solana validator nodes.

.DESCRIPTION
Generates identity, vote, and stake keypairs needed to run an Agave validator.
Also can generate authorized-withdrawer keypair.

.PARAMETER KeysDir
Directory to store generated keypairs. Default: ./keys

.PARAMETER OnlyIdentity
Only generate the identity keypair.

.PARAMETER Force
Overwrite existing keypairs without prompting.

.EXAMPLE
.\New-AgaveKeys.ps1 -KeysDir ./my-keys

.EXAMPLE
.\New-AgaveKeys.ps1 -OnlyIdentity -Force
#>
param(
    [string]$KeysDir,
    [switch]$OnlyIdentity,
    [switch]$Force
)

$ErrorActionPreference = "Stop"
. "$PSScriptRoot/Agave-Config.ps1"

if (-not $KeysDir) { $KeysDir = $script:DefaultKeysDir }

$keypairs = @(
    @{Name="validator-keypair.json"; Desc="Validator Identity Keypair"},
    @{Name="vote-account-keypair.json"; Desc="Vote Account Keypair"},
    @{Name="stake-account-keypair.json"; Desc="Stake Account Keypair"}
)

if (-not $OnlyIdentity) {
    $keypairs += @{Name="authorized-withdrawer-keypair.json"; Desc="Authorized Withdrawer Keypair"}
}

Write-Host "=== Agave Keypair Generation ===" -ForegroundColor Cyan
Write-Host "Keys directory: $KeysDir" -ForegroundColor Cyan
Write-Host ""

if (-not (Test-Path -LiteralPath $KeysDir)) {
    New-Item -ItemType Directory -Path $KeysDir -Force | Out-Null
    Write-Host "Created keys directory: $KeysDir" -ForegroundColor Green
}

$solanaKeygen = Get-BinaryName "solana-keygen"

foreach ($kp in $keypairs) {
    $kpPath = "$KeysDir/$($kp.Name)"
    $exists = Test-Path -LiteralPath $kpPath

    if ($exists) {
        if (-not $Force) {
            Write-Host "  [SKIP] $($kp.Desc) already exists at: $kpPath" -ForegroundColor Yellow
            continue
        }
        Write-Host "  [OVERWRITE] $($kp.Desc)" -ForegroundColor Magenta
    } else {
        Write-Host "  [CREATE] $($kp.Desc)" -ForegroundColor Green
    }

    if ($script:BuildType -eq "cargo") {
        & cargo run --bin solana-keygen -- new --no-passphrase --force -o "$kpPath" 2>&1 | Out-Null
    } else {
        if (-not (Test-Path -LiteralPath $solanaKeygen)) {
            Write-Error "Binary not found: $solanaKeygen. Build first with 'cargo build --release' or set AGAVE_BUILD_TYPE=cargo"
            exit 1
        }
        & $solanaKeygen new --no-passphrase --force -o "$kpPath" 2>&1 | Out-Null
    }

    if ($LASTEXITCODE -eq 0) {
        Write-Host "    -> Saved to: $kpPath" -ForegroundColor Gray
    } else {
        Write-Error "Failed to generate $($kp.Desc)"
        exit 1
    }
}

Write-Host ""
Write-Host "=== Key Generation Complete ===" -ForegroundColor Cyan
Write-Host ""
Write-Host "Generated files in: $KeysDir" -ForegroundColor Green
Get-ChildItem -LiteralPath $KeysDir | Format-Table Name, Length, LastWriteTime -AutoSize

Write-Host ""
Write-Host "Your validator identity public key:" -ForegroundColor Yellow
$identityPubkey = if ($script:BuildType -eq "cargo") {
    & cargo run --bin solana-keygen -- pubkey "$KeysDir/validator-keypair.json" 2>$null
} else {
    & $solanaKeygen pubkey "$KeysDir/validator-keypair.json" 2>$null
}
if ($LASTEXITCODE -eq 0) {
    Write-Host "  $identityPubkey" -ForegroundColor White
}
