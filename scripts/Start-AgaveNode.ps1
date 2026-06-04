<#
.SYNOPSIS
Agave Node Launcher - Interactive menu for managing Agave/Solana nodes.

.DESCRIPTION
Provides an interactive menu to:
  1) Start a full voting validator
  2) Start an RPC node (non-voting)
  3) Start an archive node (full history)
  4) Start a restricted repair-only node
  5) Start a local test validator
  6) Create genesis for a new cluster
  7) Generate keypairs
  8) Configure environment

.EXAMPLE
.\scripts\Start-AgaveNode.ps1

.EXAMPLE
.\scripts\Start-AgaveNode.ps1 -Cluster devnet
#>
param(
    [string]$Cluster,
    [string]$LedgerDir,
    [string]$KeysDir
)

$ErrorActionPreference = "Stop"
. "$PSScriptRoot/Agave-Config.ps1"

if (-not $Cluster) { $Cluster = $script:DefaultCluster }
if (-not $LedgerDir) { $LedgerDir = $script:DefaultLedgerDir }
if (-not $KeysDir) { $KeysDir = $script:DefaultKeysDir }

function Show-Menu {
    Clear-Host
    Write-Host "============================================" -ForegroundColor Cyan
    Write-Host "        Agave Node Launcher v4.2.0" -ForegroundColor Cyan
    Write-Host "============================================" -ForegroundColor Cyan
    Write-Host ""
    Write-Host "Environment:" -ForegroundColor Yellow
    Write-Host "  Cluster:       $Cluster" -ForegroundColor White
    Write-Host "  Build type:    $script:BuildType" -ForegroundColor White
    Write-Host "  Ledger dir:    $LedgerDir" -ForegroundColor White
    Write-Host "  Keys dir:      $KeysDir" -ForegroundColor White
    Write-Host "  Project root:  $script:AgaveProjectRoot" -ForegroundColor White
    Write-Host ""
    Write-Host "Node Types:" -ForegroundColor Yellow
    Write-Host "  1. Full Validator (voting)" -ForegroundColor Green
    Write-Host "     - Participates in consensus, validates & votes" -ForegroundColor Gray
    Write-Host "  2. RPC Node (non-voting)" -ForegroundColor Green
    Write-Host "     - Full RPC endpoint, no voting" -ForegroundColor Gray
    Write-Host "  3. Archive Node (full history)" -ForegroundColor Green
    Write-Host "     - Stores complete transaction history" -ForegroundColor Gray
    Write-Host "  4. Restricted Repair-Only Node" -ForegroundColor Green
    Write-Host "     - Minimal exposure, secure data access" -ForegroundColor Gray
    Write-Host "  5. Local Test Validator" -ForegroundColor Green
    Write-Host "     - Single-node dev environment" -ForegroundColor Gray
    Write-Host ""
    Write-Host "Tools:" -ForegroundColor Yellow
    Write-Host "  6. Create Genesis (new private cluster)" -ForegroundColor Green
    Write-Host "  7. Generate Keypairs" -ForegroundColor Green
    Write-Host "  8. Configure Environment" -ForegroundColor Green
    Write-Host ""
    Write-Host "  Q. Quit" -ForegroundColor Red
    Write-Host ""
}

function Show-ConfigMenu {
    Clear-Host
    Write-Host "=== Configure Environment ===" -ForegroundColor Cyan
    Write-Host ""

    Write-Host "Current settings:" -ForegroundColor Yellow
    Write-Host "  1) Cluster:          $Cluster"
    Write-Host "  2) Build type:       $script:BuildType"
    Write-Host "  3) Project root:     $script:AgaveProjectRoot"
    Write-Host "  4) Ledger directory: $LedgerDir"
    Write-Host "  5) Keys directory:   $KeysDir"
    Write-Host ""
    Write-Host "  6) Show cluster info"
    Write-Host "  7) Build the project"
    Write-Host ""
    Write-Host "  B. Back to main menu"
    Write-Host "  Q. Quit"
    Write-Host ""

    $choice = Read-Host "Select option (1-7, B, Q)"
    switch ($choice) {
        "1" {
            $newCluster = Read-Host "Cluster (mainnet-beta, testnet, devnet, localhost) [$Cluster]"
            if ($newCluster) {
                $script:DefaultCluster = $newCluster
                $global:Cluster = $newCluster
            }
        }
        "2" {
            Write-Host "Build types: release, debug, installed, cargo"
            $newBuild = Read-Host "Build type [$script:BuildType]"
            if ($newBuild) { $script:BuildType = $newBuild; $global:BuildType = $newBuild }
        }
        "3" {
            $newRoot = Read-Host "Project root path [$script:AgaveProjectRoot]"
            if ($newRoot) { $script:AgaveProjectRoot = $newRoot; $global:AgaveProjectRoot = $newRoot }
        }
        "4" {
            $newLedger = Read-Host "Ledger directory [$LedgerDir]"
            if ($newLedger) { $global:LedgerDir = $newLedger }
        }
        "5" {
            $newKeys = Read-Host "Keys directory [$KeysDir]"
            if ($newKeys) { $global:KeysDir = $newKeys }
        }
        "6" {
            Write-Host ""
            Write-Host "=== Cluster Info ===" -ForegroundColor Cyan
            Write-Host "  $Cluster entrypoints: $(Get-Entrypoint $Cluster -join ', ')"
            $gh = Get-GenesisHash $Cluster
            if ($gh) { Write-Host "  Genesis hash: $gh" }
            Write-Host "  Known validators: $((Get-KnownValidators $Cluster).Count)"
            Write-Host ""
            Read-Host "Press Enter to continue"
        }
        "7" {
            Write-Host "Building project (this may take a while)..." -ForegroundColor Yellow
            Push-Location $script:AgaveProjectRoot
            try {
                if ($script:BuildType -eq "release") {
                    & cargo build --release 2>&1
                } else {
                    & cargo build 2>&1
                }
                if ($LASTEXITCODE -eq 0) {
                    Write-Host "Build successful!" -ForegroundColor Green
                } else {
                    Write-Host "Build failed with exit code: $LASTEXITCODE" -ForegroundColor Red
                }
            } finally {
                Pop-Location
            }
            Read-Host "Press Enter to continue"
        }
        "b" { return }
        "q" { exit }
    }
}

function Select-NodeCluster {
    param([string]$NodeType)
    Write-Host ""
    Write-Host "Quick select cluster:" -ForegroundColor Yellow
    Write-Host "  1) mainnet-beta"
    Write-Host "  2) testnet"
    Write-Host "  3) devnet"
    Write-Host "  4) localhost"
    Write-Host "  (Enter) Use current: $Cluster"
    $sel = Read-Host "Select (1-4)"
    switch ($sel) {
        "1" { return "mainnet-beta" }
        "2" { return "testnet" }
        "3" { return "devnet" }
        "4" { return "localhost" }
        default { return $Cluster }
    }
}

function Confirm-Start {
    param([string]$NodeType)
    Write-Host ""
    Write-Host "Ready to start $NodeType. Proceed?" -ForegroundColor Yellow
    $confirm = Read-Host "Start? (Y/n)"
    return ($confirm -ne "n" -and $confirm -ne "N")
}

# Main loop
while ($true) {
    Show-Menu
    $choice = Read-Host "Select option (1-8, Q)"

    switch ($choice) {
        "1" {
            # Full Validator
            $c = Select-NodeCluster "full validator"
            if (Confirm-Start "full validator") {
                & "$PSScriptRoot/Start-AgaveValidator.ps1" -Cluster $c -LedgerDir $LedgerDir -KeysDir $KeysDir
            }
        }
        "2" {
            # RPC Node
            $c = Select-NodeCluster "RPC node"
            if (Confirm-Start "RPC node") {
                & "$PSScriptRoot/Start-AgaveRpcNode.ps1" -Cluster $c -LedgerDir $LedgerDir -KeysDir $KeysDir
            }
        }
        "3" {
            # Archive Node
            $c = Select-NodeCluster "archive node"
            if (Confirm-Start "archive node") {
                & "$PSScriptRoot/Start-AgaveArchiveNode.ps1" -Cluster $c -LedgerDir $LedgerDir -KeysDir $KeysDir
            }
        }
        "4" {
            # Repair-Only Node
            $c = Select-NodeCluster "repair-only node"
            if (Confirm-Start "repair-only node") {
                & "$PSScriptRoot/Start-AgaveRepairNode.ps1" -Cluster $c -LedgerDir $LedgerDir -KeysDir $KeysDir
            }
        }
        "5" {
            # Test Validator
            if (Confirm-Start "test validator") {
                & "$PSScriptRoot/Start-AgaveTestValidator.ps1" -LedgerDir "$LedgerDir-test"
            }
        }
        "6" {
            # Genesis
            Write-Host ""
            Write-Host "=== Create Genesis ===" -ForegroundColor Cyan
            $genCluster = "development"
            Write-Host "Cluster type for genesis:"
            Write-Host "  1) development (local dev, warmup epochs)"
            Write-Host "  2) devnet"
            Write-Host "  3) testnet"
            $sel = Read-Host "Select (1-3)"
            switch ($sel) {
                "2" { $genCluster = "devnet" }
                "3" { $genCluster = "testnet" }
            }
            & "$PSScriptRoot/New-AgaveGenesis.ps1" -ClusterType $genCluster -LedgerDir "$LedgerDir/genesis" -KeysDir $KeysDir
            Read-Host "`nPress Enter to continue"
        }
        "7" {
            # Keypairs
            & "$PSScriptRoot/New-AgaveKeys.ps1" -KeysDir $KeysDir
            Read-Host "`nPress Enter to continue"
        }
        "8" {
            # Configure
            Show-ConfigMenu
        }
        "q" { exit }
        default {
            Write-Host "Invalid option. Press Enter to continue..." -ForegroundColor Red
            Read-Host
        }
    }
}
