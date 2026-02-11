#!/bin/bash
#
# 为 DSTest 生成 3 节点 Aptos genesis
# 使用 aptos CLI 的完整 genesis 工作流
#
set -e

APTOS="/home/luanli/aptos-core/target/release/aptos"
NUM_NODES=3
BASE_DIR="/home/luanli/dstest/aptos/genesis_staging"
FRAMEWORK_DIR="/home/luanli/aptos-core/aptos-move/framework/aptos-framework/releases/artifacts/current/build"
CONFIGS_DIR="/home/luanli/dstest/aptos/configs"

echo "=========================================="
echo "  Aptos 3-Node Genesis Generator"
echo "=========================================="

# 清理
rm -rf "$BASE_DIR" "$CONFIGS_DIR"
mkdir -p "$BASE_DIR"

# ==========================================
# Step 1: 为每个节点生成密钥
# ==========================================
echo ""
echo "[1/5] 生成各节点密钥..."
for i in $(seq 0 $((NUM_NODES - 1))); do
    NODE_KEY_DIR="$BASE_DIR/keys/node$i"
    mkdir -p "$NODE_KEY_DIR"
    # 使用确定性种子(64 hex chars)
    SEED=$(printf '%064d' $((i + 1)))
    $APTOS genesis generate-keys \
        --output-dir "$NODE_KEY_DIR" \
        --random-seed "$SEED" \
        --assume-yes 2>/dev/null
    echo "    Node $i: 密钥已生成"
done

# ==========================================
# Step 2: 创建本地 git 仓库 (genesis 要求)
# ==========================================
echo ""
echo "[2/5] 创建本地 genesis 仓库..."
GIT_DIR="$BASE_DIR/genesis-repo"
mkdir -p "$GIT_DIR"
cd "$GIT_DIR"
git init --quiet
git config user.email "test@dstest.local"
git config user.name "dstest"

# 生成 layout 模板
$APTOS genesis generate-layout-template \
    --output-file "$GIT_DIR/layout.yaml" \
    --assume-yes 2>/dev/null

# 修改 layout.yaml
cat > "$GIT_DIR/layout.yaml" << LAYOUT_EOF
---
root_key: "F22409A93D1CD12D2FC92B5F8EB84CDCD24C348E32B3E7A720F3D2E288E63394"
users:
LAYOUT_EOF

for i in $(seq 0 $((NUM_NODES - 1))); do
    echo "  - \"node$i\"" >> "$GIT_DIR/layout.yaml"
done

cat >> "$GIT_DIR/layout.yaml" << LAYOUT_EOF
chain_id: 4
allow_new_validators: false
epoch_duration_secs: 7200
is_test: true
min_stake: 100000000000000
min_voting_threshold: 100000000000000
max_stake: 100000000000000000
recurring_lockup_duration_secs: 86400
required_proposer_stake: 100000000000000
rewards_apy_percentage: 10
voting_duration_secs: 43200
voting_power_increase_limit: 20
employee_vesting_start: 1663456089
employee_vesting_period_duration: 5184000
LAYOUT_EOF

echo "    layout.yaml 已创建"

# 复制 framework - 使用编译时生成的 head.mrb
FRAMEWORK_FILE="/home/luanli/aptos-core/target/release/build/aptos-cached-packages-e54d5ba808cf0535/out/head.mrb"
if [ ! -f "$FRAMEWORK_FILE" ]; then
    # 兜底: 找 target 目录下最新的 head.mrb
    FRAMEWORK_FILE=$(find /home/luanli/aptos-core/target -name "head.mrb" -newer /home/luanli/aptos-core/target/release/aptos-node 2>/dev/null | head -1)
fi
if [ ! -f "$FRAMEWORK_FILE" ]; then
    FRAMEWORK_FILE=$(find /home/luanli/aptos-core/target -name "head.mrb" 2>/dev/null | head -1)
fi
if [ -n "$FRAMEWORK_FILE" ]; then
    cp "$FRAMEWORK_FILE" "$GIT_DIR/framework.mrb"
    echo "    framework.mrb 已复制: $FRAMEWORK_FILE"
else
    echo "    警告: 未找到 framework.mrb, 尝试继续..."
fi

# 初始提交
cd "$GIT_DIR"
git add -A
git commit -m "initial layout" --quiet

# ==========================================
# Step 3: 为每个节点设置验证者配置
# ==========================================
echo ""
echo "[3/5] 设置各节点验证者配置..."

# 节点监听在 BaseReplicaPort + i + 1
BASE_REPLICA_PORT=7000

for i in $(seq 0 $((NUM_NODES - 1))); do
    NODE_KEY_DIR="$BASE_DIR/keys/node$i"
    LISTEN_PORT=$((BASE_REPLICA_PORT + i + 1))

    $APTOS genesis set-validator-configuration \
        --username "node$i" \
        --owner-public-identity-file "$NODE_KEY_DIR/public-keys.yaml" \
        --validator-host "127.0.0.1:$LISTEN_PORT" \
        --stake-amount 100000000000000 \
        --join-during-genesis \
        --local-repository-dir "$GIT_DIR" 2>/dev/null

    echo "    Node $i: validator-host=127.0.0.1:$LISTEN_PORT"
done

cd "$GIT_DIR"
git add -A
git commit -m "add validators" --quiet

# ==========================================
# Step 4: 生成 genesis
# ==========================================
echo ""
echo "[4/5] 生成 genesis.blob 和 waypoint..."

GENESIS_OUT="$BASE_DIR/genesis-output"
mkdir -p "$GENESIS_OUT"

$APTOS genesis generate-genesis \
    --local-repository-dir "$GIT_DIR" \
    --output-dir "$GENESIS_OUT" \
    --assume-yes 2>/dev/null

if [ ! -f "$GENESIS_OUT/genesis.blob" ]; then
    echo "    错误: genesis.blob 未生成!"
    echo "    检查 $GIT_DIR 目录内容..."
    ls -la "$GIT_DIR"/
    exit 1
fi

echo "    genesis.blob 已生成 ($(du -h "$GENESIS_OUT/genesis.blob" | cut -f1))"
echo "    waypoint: $(cat "$GENESIS_OUT/waypoint.txt")"

# ==========================================
# Step 5: 组装每个节点的完整配置
# ==========================================
echo ""
echo "[5/5] 组装节点配置到 $CONFIGS_DIR ..."
mkdir -p "$CONFIGS_DIR"

WAYPOINT=$(cat "$GENESIS_OUT/waypoint.txt")

for i in $(seq 0 $((NUM_NODES - 1))); do
    NODE_DIR="$CONFIGS_DIR/node$i"
    NODE_KEY_DIR="$BASE_DIR/keys/node$i"
    mkdir -p "$NODE_DIR/data"

    # 复制 genesis.blob 和 waypoint
    cp "$GENESIS_OUT/genesis.blob" "$NODE_DIR/"
    cp "$GENESIS_OUT/waypoint.txt" "$NODE_DIR/"

    # 复制密钥文件
    cp "$NODE_KEY_DIR/validator-identity.yaml" "$NODE_DIR/"
    [ -f "$NODE_KEY_DIR/vfn-identity.yaml" ] && cp "$NODE_KEY_DIR/vfn-identity.yaml" "$NODE_DIR/"

    LISTEN_PORT=$((BASE_REPLICA_PORT + i + 1))
    ADMIN_PORT=$((9200 + i))
    INSPECTION_PORT=$((9100 + i))
    API_PORT=$((8080 + i))
    BACKUP_PORT=$((6180 + i))

    cat > "$NODE_DIR/node.yaml" << NODE_EOF
---
base:
  role: validator
  data_dir: "$NODE_DIR/data"
  waypoint:
    from_config: "$WAYPOINT"

consensus:
  safety_rules:
    service:
      type: thread
    backend:
      type: on_disk_storage
      path: "$NODE_DIR/secure_storage.json"
    initial_safety_rules_config:
      from_file:
        identity_blob_path: "$NODE_DIR/validator-identity.yaml"
        waypoint:
          from_config: "$WAYPOINT"
  quorum_store_poll_time_ms: 1000
  quorum_store:
    num_workers_for_remote_batches: 1

execution:
  genesis_file_location: "$NODE_DIR/genesis.blob"
  concurrency_level: 1

api:
  enabled: false

admin_service:
  address: "127.0.0.1"
  port: $ADMIN_PORT

inspection_service:
  address: "127.0.0.1"
  port: $INSPECTION_PORT

storage:
  backup_service_address: "127.0.0.1:$BACKUP_PORT"

logger:
  level: INFO

state_sync:
  data_streaming_service:
    progress_check_interval_ms: 10000
  state_sync_driver:
    enable_auto_bootstrapping: true
    progress_check_interval_ms: 10000
    max_connection_deadline_secs: 30

peer_monitoring_service:
  enable_peer_monitoring_client: false

validator_network:
  discovery_method: none
  listen_address: "/ip4/127.0.0.1/tcp/$LISTEN_PORT"
  mutual_authentication: true
  network_id: validator
  identity:
    type: from_file
    path: "$NODE_DIR/validator-identity.yaml"
  seed_addrs: {}
  seeds: {}
  max_connection_delay_ms: 10000
  connectivity_check_interval_ms: 10000
  max_outbound_connections: 6
  max_inbound_connections: 100
  ping_interval_ms: 10000
  ping_timeout_ms: 20000
  ping_failures_tolerated: 3

full_node_networks: []

mempool:
  max_broadcasts_per_peer: 1
  shared_mempool_max_concurrent_inbound_syncs: 1
NODE_EOF

    echo "    Node $i: listen=$LISTEN_PORT, admin=$ADMIN_PORT, inspection=$INSPECTION_PORT"
done

echo ""
echo "=========================================="
echo "  Genesis 生成完成!"
echo "=========================================="
echo ""
echo "节点配置目录: $CONFIGS_DIR"
echo "节点数量: $NUM_NODES"
echo "Waypoint: $WAYPOINT"
echo ""
echo "下一步: 运行 update_seed_addrs.py 更新 seed_addrs"
echo "然后: cd /home/luanli/dstest && ./cmd/dstest/dstest run -c aptos/aptos.yml"
