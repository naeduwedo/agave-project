# Agave Node Scripts Configuration
# Edit this file to match your environment

# Path to Agave project root (where Cargo.toml is)
$script:AgaveProjectRoot = if ($env:AGAVE_PROJECT_ROOT) {
    $env:AGAVE_PROJECT_ROOT
} else {
    Resolve-Path "$PSScriptRoot/.."
}

# Binary selection: "release" | "debug" | "installed" | "cargo"
$script:BuildType = if ($env:AGAVE_BUILD_TYPE) { $env:AGAVE_BUILD_TYPE } else { "release" }

# For "installed" mode, specify the install directory
$script:AgaveInstallDir = if ($env:AGAVE_INSTALL_DIR) { $env:AGAVE_INSTALL_DIR } else { "$env:HOME/.local/share/solana/install/active_release/bin" }

# Default directories
$script:DefaultLedgerDir = if ($env:AGAVE_LEDGER_DIR) { $env:AGAVE_LEDGER_DIR } else { "$PWD/ledger" }
$script:DefaultKeysDir = if ($env:AGAVE_KEYS_DIR) { $env:AGAVE_KEYS_DIR } else { "$PWD/keys" }
$script:DefaultSnapshotsDir = if ($env:AGAVE_SNAPSHOTS_DIR) { $env:AGAVE_SNAPSHOTS_DIR } else { "$PWD/snapshots" }
$script:DefaultLogsDir = if ($env:AGAVE_LOGS_DIR) { $env:AGAVE_LOGS_DIR } else { "$PWD/logs" }
$script:DefaultAccountsDir = if ($env:AGAVE_ACCOUNTS_DIR) { $env:AGAVE_ACCOUNTS_DIR } else { "$PWD/accounts" }

# Cluster settings (mainnet-beta, testnet, devnet, localhost)
$script:DefaultCluster = if ($env:AGAVE_CLUSTER) { $env:AGAVE_CLUSTER } else { "devnet" }

function Get-BinaryPath {
    param([string]$BinaryName)
    switch ($script:BuildType) {
        "release" { return "$script:AgaveProjectRoot/target/release/$BinaryName.exe" }
        "debug" { return "$script:AgaveProjectRoot/target/debug/$BinaryName.exe" }
        "installed" { return "$script:AgaveInstallDir/$BinaryName.exe" }
        "cargo" { return $null }
        default { return "$script:AgaveProjectRoot/target/release/$BinaryName.exe" }
    }
}

function Get-BinaryName {
    param([string]$BinaryName)
    if ($script:BuildType -eq "cargo") {
        return "cargo"
    }
    return (Get-BinaryPath $BinaryName)
}

function Get-CargoRunArgs {
    param([string]$BinaryName)
    return "run --bin $BinaryName --release --"
}

function Get-GenesisHash {
    param([string]$ClusterType)
    switch ($ClusterType) {
        "mainnet-beta" { return "5eykt4UsFv8P8NJdTREpY1vzqKqZKvdpKuc147dw2N9d" }
        "testnet" { return "4uhcVJyU9pJkvQyS88uRDis3NMjLBCnT2mEsbY2Tq4yR" }
        "devnet" { return "EtWTRABZaYq6iMfeYKouRu166VU2xqa1wcaWox8kWrB" }
        default { return $null }
    }
}

function Get-Entrypoint {
    param([string]$ClusterType)
    switch ($ClusterType) {
        "mainnet-beta" { return @("entrypoint.mainnet-beta.solana.com:8001") }
        "testnet" { return @("entrypoint.testnet.solana.com:8001") }
        "devnet" { return @("entrypoint.devnet.solana.com:8001") }
        "localhost" { return @() }
        default { return @("entrypoint.devnet.solana.com:8001") }
    }
}

function Get-KnownValidators {
    param([string]$ClusterType)
    switch ($ClusterType) {
        "mainnet-beta" { return @(
            "7Np41oeYqPefeNQEHSyk1oETwjTtNwYKZvGxRjFgMwPG",
            "ChorusmKJoTqLREmSByuiyoQKeYxcKUfpP8rHEjFBqk",
            "GdnSyH3KtwYcQdTG2JCQb5GYKD1tcWJRoqYLMkTFLm9"
        )}
        "testnet" { return @(
            "5D1kN1uHMQEpr8NLQVNqdnuYSMN39JhBfV5LJx1KngM"
        )}
        "devnet" { return @(
            "dv1ZAGvdsz5hHLwWbVxSvSHEdg8CJeamt1sPq4QnAHx"
        )}
        default { return @() }
    }
}
