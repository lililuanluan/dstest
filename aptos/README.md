# Aptos 3-Node Consensus Test via DSTest

This directory contains configuration and scripts to run a 3-node Aptos validator cluster under DSTest's TCP interceptor framework.

## Architecture

```
  Node 0 (port 7001)  <-->  TCP Interceptors (ports 10001-10007)  <-->  Node 1 (port 7002)
                                    |
                              Node 2 (port 7003)
```

- **3 validator nodes**: Each runs `aptos-node` with an independent validator identity
- **TCP interceptors**: DSTest inserts transparent TCP proxies between all node pairs
  - Port mapping: `interceptor_port = BaseInterceptorPort + sender * NumReplicas + receiver`
  - Each interceptor forwards traffic bidirectionally using `io.Copy`
- **Noise protocol**: Nodes connect via `/ip4/127.0.0.1/tcp/<port>/noise-ik/<pubkey>/handshake/0`
- **Seeds with `role: Validator`**: Critical -- using `seed_addrs` would default to `ValidatorFullNode` role and break consensus

## Quick Start

```bash
# Full run: build + genesis + test
./run.sh

# Skip Go build (reuse existing binary)
./run.sh --skip-build

# Skip genesis (reuse existing node configs)
./run.sh --skip-build --skip-genesis
```

## Files

| File | Description |
|------|-------------|
| `run.sh` | Main entry point -- orchestrates the full pipeline |
| `aptos.yml` | DSTest configuration (3 replicas, PCT scheduler) |
| `gen_multinode_genesis.sh` | Generates keys, genesis.blob, and node configs for 3 validators |
| `update_seed_addrs.py` | Updates `node.yaml` with correct `seeds` (Validator role + Noise addresses) |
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

- Aptos node binary: `$APTOS_CORE/target/release/aptos-node` (built by `run.sh` step 1)
- Aptos CLI: `$APTOS_CORE/target/release/aptos` (built by `run.sh` step 2)
- `APTOS_CORE` env var pointing to the aptos-core repo (default: sibling directory `../aptos-core`)
- Python 3 with `pyyaml` and `cryptography` packages (available in `.venv`)
- Go toolchain (for building dstest)
