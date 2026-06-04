# Agave 节点管理脚本使用说明

Solana 区块链验证器客户端 **Agave** 的 Windows PowerShell 节点管理工具集，
适用于主网、测试网、开发网以及本地私有集群的部署与运维。

---

## 目录

- [快速开始](#快速开始)
- [环境配置](#环境配置)
- [脚本总览](#脚本总览)
- [交互式菜单（推荐）](#交互式菜单推荐)
- [节点类型详解](#节点类型详解)
- [私有集群部署](#私有集群部署)
- [常用操作示例](#常用操作示例)
- [故障排查](#故障排查)

---

## 快速开始

### 前提条件

- Windows 10/11 或 Windows Server 2019+
- Rust 工具链（如从源码构建）
- 或已安装 `agave-install` 的二进制发布版

### 一键启动交互菜单

```powershell
# 进入项目根目录，运行：
.\scripts\Start-AgaveNode.ps1
```

### 直接连接 devnet 启动 RPC 节点

```powershell
.\scripts\Start-AgaveRpcNode.ps1 -Cluster devnet -RpcPort 8899
```

### 启动本地测试验证器

```powershell
.\scripts\Start-AgaveTestValidator.ps1
```

---

## 环境配置

### 配置方式

**方式一：环境变量（推荐）**

```powershell
# 构建类型：release | debug | cargo | installed
$env:AGAVE_BUILD_TYPE = "cargo"

# 项目根目录
$env:AGAVE_PROJECT_ROOT = "D:\z4-project\agave\agave"

# 默认集群
$env:AGAVE_CLUSTER = "devnet"

# 自定义目录
$env:AGAVE_LEDGER_DIR = "D:\solana-data\ledger"
$env:AGAVE_KEYS_DIR = "D:\solana-data\keys"
```

**方式二：编辑配置文件**
直接修改 `scripts\Agave-Config.ps1` 中的默认值。

**方式三：交互菜单**
在交互菜单中按 `8` 进入配置项，可实时修改。

### 构建类型说明

| 类型 | 说明 | 二进制路径 |
|------|------|-----------|
| `release`（默认） | 通过 `cargo build --release` 编译 | `target/release/*.exe` |
| `debug` | 通过 `cargo build` 编译 | `target/debug/*.exe` |
| `cargo` | 每次运行时自动 `cargo run` | 不预先编译，直接跑 |
| `installed` | 使用 `agave-install` 安装的版本 | `$env:AGAVE_INSTALL_DIR` |

> 首次使用建议设 `$env:AGAVE_BUILD_TYPE = "cargo"` 跳过编译步骤，
> 确认运行正常后再用 `release` 编译优化版本。

---

## 脚本总览

```
scripts/
├── Start-AgaveNode.ps1          # [主入口] 交互式菜单
├── Agave-Config.ps1             # [配置] 共享配置和工具函数
├── New-AgaveKeys.ps1            # [工具] 生成密钥对
├── New-AgaveGenesis.ps1         # [工具] 创建创世块
├── Start-AgaveValidator.ps1     # [节点] 全量验证节点（投票）
├── Start-AgaveRpcNode.ps1       # [节点] RPC 节点（非投票）
├── Start-AgaveArchiveNode.ps1   # [节点] 归档节点（全历史）
├── Start-AgaveRepairNode.ps1    # [节点] 受限修复节点
└── Start-AgaveTestValidator.ps1 # [节点] 本地测试验证器
```

---

## 交互式菜单（推荐）

```powershell
.\scripts\Start-AgaveNode.ps1
```

菜单提供以下选项：

```
  1. Full Validator (voting)      — 全量验证节点
  2. RPC Node (non-voting)        — RPC 节点
  3. Archive Node (full history)   — 归档节点
  4. Restricted Repair-Only Node  — 受限修复节点
  5. Local Test Validator          — 本地测试验证器
  6. Create Genesis                — 创建私有集群创世块
  7. Generate Keypairs             — 生成密钥对
  8. Configure Environment         — 环境配置
  Q. Quit
```

选择节点类型后，菜单会询问目标集群，确认后即启动节点。

---

## 节点类型详解

### 1. 全量验证节点（投票）

**用途：** 参与 Solana 共识，验证交易并投票。运行在公网，有 SOL 质押。

```powershell
.\scripts\Start-AgaveValidator.ps1 -Cluster mainnet-beta -KeysDir .\keys
```

**关键参数：**

| 参数 | 说明 | 默认值 |
|------|------|--------|
| `-RpcPort` | JSON RPC 端口 | 8899 |
| `-GossipPort` | Gossip 端口 | 8001 |
| `-LimitLedgerSize` | 限制账本大小 | true |
| `-NoVoting` | 启动时不投票（转为 RPC 节点） | 否 |
| `-Entrypoint` | 自定义接入点，可重复指定 | 由 `-Cluster` 自动获取 |
| `-KnownValidator` | 已知验证者公钥，可重复指定 | 由 `-Cluster` 自动获取 |
| `-AccountIndex` | 账户索引类型：program-id, spl-token-mint, spl-token-owner | 无 |
| `-EnableRpcTransactionHistory` | 启用 RPC 交易历史查询 | 否 |
| `-FullSnapshotInterval` | 全量快照间隔（槽位） | 200000 |
| `-IncrementalSnapshotInterval` | 增量快照间隔（槽位） | 4000 |
| `-ExtraArgs` | 透传额外参数 | 无 |

**示例：带账户索引的验证节点**

```powershell
.\scripts\Start-AgaveValidator.ps1 -Cluster devnet `
    -AccountIndex program-id, spl-token-mint, spl-token-owner `
    -EnableRpcTransactionHistory
```

---

### 2. RPC 节点（非投票）

**用途：** 不参与共识，作为 JSON RPC 端点供 dApp、浏览器等查询使用。
不会暴露投票端口，攻击面更小。

```powershell
.\scripts\Start-AgaveRpcNode.ps1 -Cluster mainnet-beta -FullRpcAPI
```

**关键参数：**

| 参数 | 说明 | 默认值 |
|------|------|--------|
| `-RpcPort` | JSON RPC 端口 | 8899 |
| `-RpcBindAddress` | RPC 绑定地址 | 0.0.0.0 |
| `-FullRpcAPI` | 启用完整 RPC API（含所有索引 + 交易历史） | 否 |
| `-EnableRpcTransactionHistory` | 启用交易历史 | 否 |
| `-AccountIndex` | 账户索引类型 | 无 |

**示例：标准 RPC 节点（带基本索引）**

```powershell
.\scripts\Start-AgaveRpcNode.ps1 -Cluster devnet `
    -RpcPort 8899 `
    -AccountIndex program-id, spl-token-owner
```

---

### 3. 归档节点（全历史）

**用途：** 存储集群的**完整交易历史**，不裁剪账本。适合区块浏览器和数据服务。需要大量磁盘空间。

```powershell
.\scripts\Start-AgaveArchiveNode.ps1 -Cluster mainnet-beta
```

**关键参数：**

| 参数 | 说明 | 默认值 |
|------|------|--------|
| `-NoLimitLedgerSize` | 不限制账本大小（归档模式） | 否（默认限制 500GB） |
| `-RpcPort` | JSON RPC 端口 | 8899 |

> ⚠️ 归档节点自动启用 `--enable-rpc-transaction-history` 并添加全部三种账户索引（program-id, spl-token-mint, spl-token-owner）。

---

### 4. 受限修复节点

**用途：** 运行在**最小暴露模式**下，不发布 Gossip/TPU/TVU/Repair 端口。
适合防火墙后的数据访问、私有快照服务。隐式启用 `--no-voting`。

```powershell
.\scripts\Start-AgaveRepairNode.ps1 -Cluster mainnet-beta
```

---

### 5. 本地测试验证器

**用途：** 单节点开发环境，基于 `solana-test-validator`。
支持克隆账户/程序、跳跃到指定槽位、自定义 BPF 程序。

```powershell
.\scripts\Start-AgaveTestValidator.ps1 -SlotsPerEpoch 32 -RpcPort 8899
```

**关键参数：**

| 参数 | 说明 |
|------|------|
| `-SlotsPerEpoch` | 每个 epoch 的槽位数（默认 32） |
| `-WarpSlot` | 跳跃到指定槽位 |
| `-CloneAccount` | 从集群克隆账户（格式：ADDRESS 或 ADDRESS:SLOT） |
| `-CloneProgram` | 从集群克隆程序 |
| `-BpfProgram` | 加载 BPF/SBF 程序（格式："ADDRESS PROGRAM.SO"） |
| `-DeactivateFeature` | 停用指定 feature |
| `-Url` | 克隆来源的 RPC URL |
| `-NoFaucet` | 禁用水龙头 |

**示例：克隆账户和程序**

```powershell
.\scripts\Start-AgaveTestValidator.ps1 `
    -CloneAccount "4fUN4NskwGFJ9fBQRFWGMfmGZqKcwbe1gpWhe3UaygZt" `
    -CloneProgram "TokenkegQfeZyiNwAJbNbGKPFXCWuBvf9Ss623VQ5DA" `
    -Url "https://api.devnet.solana.com"
```

---

## 私有集群部署

完整的四步流程，从零开始启动一个私有 Solana 集群。

### 第一步：生成密钥对

```powershell
.\scripts\New-AgaveKeys.ps1 -KeysDir .\my-cluster\keys
```

生成以下文件：

| 文件 | 用途 |
|------|------|
| `validator-keypair.json` | 验证节点身份（必须备份） |
| `vote-account-keypair.json` | 投票账户 |
| `stake-account-keypair.json` | 质押账户 |
| `authorized-withdrawer-keypair.json` | 授权提款人（必须安全保管） |

> 如需快速仅生成 identity（例如给 RPC 节点用）：
> ```powershell
> .\scripts\New-AgaveKeys.ps1 -OnlyIdentity
> ```

### 第二步：创建创世块

```powershell
.\scripts\New-AgaveGenesis.ps1 `
    -ClusterType development `
    -LedgerDir .\my-cluster\ledger `
    -KeysDir .\my-cluster\keys `
    -SlotsPerEpoch 32 `
    -TicksPerSlot 8 `
    -TargetTickDuration 400
```

**关键参数：**

| 参数 | 说明 | 默认值 |
|------|------|--------|
| `-ClusterType` | 集群类型：development / devnet / testnet / mainnet-beta | development |
| `-SlotsPerEpoch` | 每个 epoch 的槽位数 | dev:32, 其他: 432000 |
| `-FaucetLamports` | 水龙头账户的 SOL 数量（lamports） | 5000000000000000 (500万 SOL) |
| `-ValidatorLamports` | 验证节点账户的 SOL 数量 | 500000000000 (500 SOL) |
| `-ValidatorStakeLamports` | 验证节点质押的 SOL 数量 | 500000000 (0.5 SOL) |
| `-TicksPerSlot` | 每个槽位的 tick 数 | 8 |
| `-HashesPerTick` | 每 tick 的哈希数（auto/sleep/数字） | auto |
| `-TargetTickDuration` | 目标 tick 时长（毫秒） | 400 |
| `-OutputGenesisFile` | 保存 genesis 参数到文件 | 无 |

### 第三步：启动 Bootstrap 验证节点

```powershell
.\scripts\Start-AgaveValidator.ps1 `
    -Cluster localhost `
    -LedgerDir .\my-cluster\ledger `
    -KeysDir .\my-cluster\keys `
    -RpcPort 8899
```

### 第四步：配置 CLI 并加入更多节点

```powershell
# 配置 Solana CLI 连接本地集群
solana config set --keypair .\my-cluster\keys\validator-keypair.json --url http://127.0.0.1:8899

# 查看集群状态
solana gossip
solana validators
solana transaction-count

# 其他节点加入集群时指向 bootstrap 节点的 IP
.\scripts\Start-AgaveValidator.ps1 `
    -Cluster localhost `
    -Entrypoint "BOOTSTRAP_IP:8001" `
    -LedgerDir .\my-cluster\validator1\ledger `
    -KeysDir .\my-cluster\validator1\keys
```

---

## 常用操作示例

### 连接到不同集群

```powershell
# 主网
.\scripts\Start-AgaveValidator.ps1 -Cluster mainnet-beta

# 测试网
.\scripts\Start-AgaveValidator.ps1 -Cluster testnet

# 开发网
.\scripts\Start-AgaveValidator.ps1 -Cluster devnet
```

### 指定自定义接入点

```powershell
.\scripts\Start-AgaveValidator.ps1 -Cluster mainnet-beta `
    -Entrypoint "custom-entrypoint.example.com:8001"
```

### 启动非投票节点（轻量 RPC）

```powershell
.\scripts\Start-AgaveRpcNode.ps1 -Cluster devnet -RpcPort 8899
```

### 使用 `cargo run` 模式（不预先编译）

```powershell
$env:AGAVE_BUILD_TYPE = "cargo"
.\scripts\Start-AgaveRpcNode.ps1 -Cluster devnet
```

### 用已知验证者加固节点安全

```powershell
.\scripts\Start-AgaveValidator.ps1 -Cluster mainnet-beta `
    -KnownValidator 7Np41oeYqPefeNQEHSyk1oETwjTtNwYKZvGxRjFgMwPG `
    -KnownValidator ChorusmKJoTqLREmSByuiyoQKeYxcKUfpP8rHEjFBqk
```

### 启动归档节点（完整历史）

```powershell
.\scripts\Start-AgaveArchiveNode.ps1 -Cluster mainnet-beta -NoLimitLedgerSize
```

---

## 故障排查

### "Binary not found" 错误

```
Binary not found: D:\...\target\release\agave-validator.exe
```

**解决方法：**

```powershell
# 方式一：编译项目
cd agave
cargo build --release

# 方式二：使用 cargo 模式（跳过编译检查）
$env:AGAVE_BUILD_TYPE = "cargo"

# 方式三：使用 agave-install 安装的版本
$env:AGAVE_BUILD_TYPE = "installed"
```

### "Identity keypair not found" 错误

```powershell
# 生成密钥对
.\scripts\New-AgaveKeys.ps1 -KeysDir .\keys
```

### 节点无法连接集群

1. 确认目标集群正常运行（访问 https://status.solana.com）
2. 检查网络连通性：
   ```powershell
   Test-NetConnection -ComputerName entrypoint.devnet.solana.com -Port 8001
   ```
3. 确认防火墙放行所需端口（8000-10000 UDP/TCP）
4. 添加 `-NoPortCheck` 跳过端口可达性检查

### 端口被占用

```powershell
# 自定义端口范围
.\scripts\Start-AgaveValidator.ps1 -RpcPort 18899 -DynamicPortRange "18002-18100"
```

### 磁盘空间不足

```powershell
# 限制账本大小（默认启用）
.\scripts\Start-AgaveValidator.ps1 -LimitLedgerSize

# 调整快照保留数量
# 在 Start-AgaveValidator.ps1 中添加参数：
# --maximum-full-snapshots-to-retain 2
# --maximum-incremental-snapshots-to-retain 3
```

### 查看详细日志

```powershell
# 日志默认保存在 logs/ 目录下
Get-Content .\logs\agave-validator-*.log -Tail 100 -Wait
```

---

## Bash/Linux 用户

虽然这些脚本专为 Windows PowerShell 编写，但 Linux/macOS 用户可参考以下等效命令：

```bash
# 编译
cargo build --release

# 全量验证节点
./target/release/agave-validator \
    --identity ~/validator-keypair.json \
    --vote-account ~/vote-account-keypair.json \
    --ledger ~/ledger \
    --rpc-port 8899 \
    --entrypoint entrypoint.devnet.solana.com:8001 \
    --limit-ledger-size \
    --log ~/agave-validator.log

# 创世块
./target/release/solana-genesis \
    --ledger ~/ledger \
    --cluster-type development \
    --bootstrap-validator <ID> <VOTE> <STAKE> \
    --bootstrap-validator-lamports 500000000000 \
    --bootstrap-validator-stake-lamports 500000000 \
    --faucet-pubkey ~/faucet-keypair.json \
    --faucet-lamports 5000000000000000 \
    --ticks-per-slot 8 \
    --slots-per-epoch 32 \
    --enable-warmup-epochs
```

---

> 更多信息请参阅项目文档：`docs/src/operations/guides/validator-start.md` 或访问 [Solana 文档](https://docs.solana.com/)。
