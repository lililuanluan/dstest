#!/bin/bash
#
# Generate 3-node Aptos genesis for DSTest
# Uses the full aptos CLI genesis workflow
#
# Expected environment variables (set by run.sh):
#   APTOS_CORE       Path to aptos-core repository
#   APTOS_CLI_BIN    Path to aptos CLI binary
#   APTOS_NODE_BIN   Path to aptos-node binary
#
set -e

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"

# Resolve APTOS_CORE: env var > default (sibling of dstest root)
DSTEST_ROOT="$(cd "$SCRIPT_DIR/.." && pwd)"
APTOS_CORE="${APTOS_CORE:-$(cd "$DSTEST_ROOT/.." && pwd)/aptos-core}"
APTOS="${APTOS_CLI_BIN:-$APTOS_CORE/target/release/aptos}"

NUM_NODES=3
BASE_DIR="$SCRIPT_DIR/genesis_staging"
CONFIGS_DIR="$SCRIPT_DIR/configs"

echo "=========================================="
echo "  Aptos 3-Node Genesis Generator"
echo "=========================================="

# Clean up
rm -rf "$BASE_DIR" "$CONFIGS_DIR"
mkdir -p "$BASE_DIR"

# ==========================================
# Step 1: Generate keys for each node
# ==========================================
echo ""
echo "[1/5] Generating keys for each node..."
for i in $(seq 0 $((NUM_NODES - 1))); do
    NODE_KEY_DIR="$BASE_DIR/keys/node$i"
    mkdir -p "$NODE_KEY_DIR"
    # Use deterministic seed (64 hex chars)
    SEED=$(printf '%064d' $((i + 1)))
    $APTOS genesis generate-keys \
        --output-dir "$NODE_KEY_DIR" \
        --random-seed "$SEED" \
        --assume-yes 2>/dev/null
    echo "    Node $i: keys generated"
done

# ==========================================
# Step 2: Create local git repo (required by genesis)
# ==========================================
echo ""
echo "[2/5] Creating local genesis repository..."
GIT_DIR="$BASE_DIR/genesis-repo"
mkdir -p "$GIT_DIR"
cd "$GIT_DIR"
git init --quiet
git config user.email "test@dstest.local"
git config user.name "dstest"

# Generate layout template
$APTOS genesis generate-layout-template \
    --output-file "$GIT_DIR/layout.yaml" \
    --assume-yes 2>/dev/null

# Modify layout.yaml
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

echo "    layout.yaml created"

# Copy framework - use head.mrb generated at build time
# Priority: 1) stable cache dir  2) release build artifacts  3) any build artifact  4) source cached-packages
FRAMEWORK_FILE="$APTOS_CORE/target/.framework_cache/head.mrb"
if [ ! -f "$FRAMEWORK_FILE" ]; then
    FRAMEWORK_FILE=$(find "$APTOS_CORE/target/release/build" -name "head.mrb" 2>/dev/null | head -1)
fi
if [ ! -f "$FRAMEWORK_FILE" ]; then
    FRAMEWORK_FILE=$(find "$APTOS_CORE/target" -name "head.mrb" 2>/dev/null | head -1)
fi
if [ ! -f "$FRAMEWORK_FILE" ]; then
    FRAMEWORK_FILE="$APTOS_CORE/aptos-move/framework/cached-packages/src/head.mrb"
fi
if [ -f "$FRAMEWORK_FILE" ]; then
    cp "$FRAMEWORK_FILE" "$GIT_DIR/framework.mrb"
    echo "    framework.mrb copied: $FRAMEWORK_FILE"
else
    echo "ERROR: framework.mrb not found under $APTOS_CORE/target/" >&2
    echo "       Make sure you have built aptos-node first:" >&2
    echo "         cd $APTOS_CORE && cargo build --release -p aptos-node" >&2
    exit 1
fi

# Initial commit
cd "$GIT_DIR"
git add -A
git commit -m "initial layout" --quiet

# ==========================================
# Step 3: Set validator configuration for each node
# ==========================================
echo ""
echo "[3/5] Setting validator configuration for each node..."

# Nodes listen on BaseReplicaPort + i + 1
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
# Step 4: Generate genesis
# ==========================================
echo ""
echo "[4/5] Generating genesis.blob and waypoint..."

GENESIS_OUT="$BASE_DIR/genesis-output"
mkdir -p "$GENESIS_OUT"

$APTOS genesis generate-genesis \
    --local-repository-dir "$GIT_DIR" \
    --output-dir "$GENESIS_OUT" \
    --assume-yes 2>/dev/null

if [ ! -f "$GENESIS_OUT/genesis.blob" ]; then
    echo "    Error: genesis.blob was not generated!"
    echo "    Check contents of $GIT_DIR ..."
    ls -la "$GIT_DIR"/
    exit 1
fi

echo "    genesis.blob generated ($(du -h "$GENESIS_OUT/genesis.blob" | cut -f1))"
echo "    waypoint: $(cat "$GENESIS_OUT/waypoint.txt")"

# ==========================================
# Step 5: Assemble complete config for each node
# ==========================================
echo ""
echo "[5/5] Assembling node configs to $CONFIGS_DIR ..."
mkdir -p "$CONFIGS_DIR"

WAYPOINT=$(cat "$GENESIS_OUT/waypoint.txt")

for i in $(seq 0 $((NUM_NODES - 1))); do
    NODE_DIR="$CONFIGS_DIR/node$i"
    NODE_KEY_DIR="$BASE_DIR/keys/node$i"
    mkdir -p "$NODE_DIR/data"

    # Copy genesis.blob and waypoint
    cp "$GENESIS_OUT/genesis.blob" "$NODE_DIR/"
    cp "$GENESIS_OUT/waypoint.txt" "$NODE_DIR/"

    # Copy key files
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
echo "  Genesis generation complete!"
echo "=========================================="
echo ""
echo "Node config directory: $CONFIGS_DIR"
echo "Number of nodes: $NUM_NODES"
echo "Waypoint: $WAYPOINT"
echo ""
echo "Next: run update_seed_addrs.py to update seeds"
echo "Then: cd $DSTEST_ROOT && ./cmd/dstest/dstest run -c aptos/aptos.yml"
