# Aptos 3-Node Consensus Test via DSTest# Aptos DSTest Integration



This directory contains configuration and scripts to run a 3-node Aptos validator cluster under DSTest's TCP interceptor framework.## 当前状态



## Architecture### 单节点测试 ✅ 可用



```使用以下命令运行单节点测试：

  Node 0 (port 7001)  ←→  TCP Interceptors (ports 10001-10007)  ←→  Node 1 (port 7002)

                                    ↕```bash

                              Node 2 (port 7003)cd /home/luanli/dstest

```./cmd/dstest/dstest run -c aptos/aptos_simple.yml

```

- **3 validator nodes**: Each runs `aptos-node` with an independent validator identity

- **TCP interceptors**: DSTest inserts transparent TCP proxies between all node pairs### 多节点测试 ⚠️ 需要设置

  - Port mapping: `interceptor_port = BaseInterceptorPort + sender * NumReplicas + receiver`

  - Each interceptor forwards traffic bidirectionally using `io.Copy`多节点测试需要：

- **Noise protocol**: Nodes connect via `/ip4/127.0.0.1/tcp/<port>/noise-ik/<pubkey>/handshake/0`1. 生成包含多个验证者的 genesis

- **Seeds with `role: Validator`**: Critical — using `seed_addrs` would default to `ValidatorFullNode` role and break consensus2. 为每个节点配置正确的 seed_addrs



## Quick Start## 文件结构



```bash- `aptos_server.sh` - 启动 Aptos 节点的脚本

# Full run: build + genesis + test- `aptos_clean.sh` - 清理脚本

./run.sh- `aptos_simple.yml` - 单节点 DSTest 配置

- `aptos.yml` - 多节点 DSTest 配置（需要多节点 genesis）

# Skip Go build (reuse existing binary)- `genesis_files/` - 生成的 genesis 文件

./run.sh --skip-build

## 重新生成单节点配置

# Skip genesis (reuse existing node configs)

./run.sh --skip-build --skip-genesis```bash

```cd /home/luanli/dstest/aptos

rm -rf genesis_files

## Filestimeout 30 /home/luanli/aptos-core/target/release/aptos node run-localnet \

    --test-dir genesis_files --force-restart --no-faucet --no-txn-stream

| File | Description |```

|------|-------------|

| `run.sh` | Main entry point — orchestrates full pipeline |## 已知问题

| `aptos.yml` | DSTest configuration (3 replicas, PCT scheduler) |

| `gen_multinode_genesis.sh` | Generates keys, genesis.blob, and node configs for 3 validators |1. 单节点会显示 "NoConnectedPeers" 警告 - 这是正常的，因为只有一个节点

| `update_seed_addrs.py` | Updates `node.yaml` with correct `seeds` (Validator role + Noise addresses) |2. 多节点需要自定义 genesis 生成流程

| `aptos_server.sh` | Starts a single Aptos node (called by DSTest per replica) |
| `aptos_clean.sh` | Kills nodes and removes runtime state |

## Port Allocation

| Service | Port Pattern |
|---------|-------------|
| Validator network | `7001`, `7002`, `7003` (BaseReplicaPort + i + 1) |
| TCP interceptors | `10000 + sender*3 + receiver` |
| Admin service | `9200 + i` |
| Inspection service | `9100 + i` |
| Backup service | `6180 + i` |

## Key Technical Notes

1. **`seeds` vs `seed_addrs`**: Aptos's `seed_addrs` hardcodes `PeerRole::ValidatorFullNode` in `merge_seeds()`. We use `seeds` with explicit `role: Validator` so nodes recognize each other as validators and form consensus.

2. **Genesis**: Generated via `aptos genesis` CLI workflow with deterministic seeds and `chain_id: 4` (test). Each node gets unique validator keys.

3. **Framework**: Uses `head.mrb` from the Aptos release build cache (not `testnet.mrb` which causes argument mismatch errors).

## Prerequisites

- Aptos node binary: `/home/luanli/aptos-core/target/release/aptos-node`
- Aptos CLI: `/home/luanli/aptos-core/target/release/aptos`
- Python 3 with `pyyaml` and `cryptography` packages
- Go toolchain (for building dstest)
