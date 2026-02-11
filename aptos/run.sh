#!/bin/bash
#
# Aptos 3-Node Consensus Test via DSTest
#
# This script orchestrates the full pipeline:
#   1. Build the Aptos node binary (Rust, ~30 min first time)
#   2. Build the Aptos CLI (Rust, ~10 min first time)
#   3. Build the dstest binary (Go)
#   4. Generate multi-node genesis (keys, genesis.blob, node configs)
#   5. Update seed addresses with correct Noise protocol format and Validator role
#   6. Clean any leftover state from previous runs
#   7. Run dstest with the Aptos configuration
#
# Usage:
#   ./run.sh                                # Full run (build everything + genesis + test)
#   ./run.sh --skip-aptos-build             # Skip Aptos Rust builds (reuse existing binaries)
#   ./run.sh --skip-build                   # Skip both Aptos and dstest builds
#   ./run.sh --skip-genesis                 # Skip genesis generation (reuse existing configs)
#   ./run.sh --skip-build --skip-genesis    # Only clean + run
#
# Environment:
#   APTOS_CORE  Path to aptos-core repo (default: ../aptos-core relative to dstest root)
#
set -e

pip install pyyaml cryptography # use .venv python


# ---- Derive all paths from script location ----
SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
DSTEST_ROOT="$(cd "$SCRIPT_DIR/.." && pwd)"
DSTEST_BIN="$DSTEST_ROOT/cmd/dstest/dstest"
APTOS_DIR="$SCRIPT_DIR"
CONFIGS_DIR="$APTOS_DIR/configs"

# Aptos-core: allow override via env var, default to sibling directory of dstest root
APTOS_CORE="${APTOS_CORE:-$(cd "$DSTEST_ROOT/.." && pwd)/aptos-core}"
export APTOS_CORE

export APTOS_NODE_BIN="$APTOS_CORE/target/release/aptos-node"
export APTOS_CLI_BIN="$APTOS_CORE/target/release/aptos"

# Python from the venv
PYTHON="$DSTEST_ROOT/.venv/bin/python3"

rm -rf "$DSTEST_ROOT/output/"

SKIP_BUILD=false
SKIP_APTOS_BUILD=false
SKIP_GENESIS=false

for arg in "$@"; do
    case "$arg" in
        --skip-build)       SKIP_BUILD=true; SKIP_APTOS_BUILD=true ;;
        --skip-aptos-build) SKIP_APTOS_BUILD=true ;;
        --skip-genesis)     SKIP_GENESIS=true ;;
        --help|-h)
            echo "Usage: $0 [--skip-build] [--skip-aptos-build] [--skip-genesis]"
            echo ""
            echo "Environment variables:"
            echo "  APTOS_CORE   Path to aptos-core repo (default: $APTOS_CORE)"
            exit 0
            ;;
        *)
            echo "Unknown option: $arg"
            exit 1
            ;;
    esac
done

echo "=========================================="
echo "  Aptos DSTest Runner"
echo "=========================================="
echo "  DSTEST_ROOT: $DSTEST_ROOT"
echo "  APTOS_CORE:  $APTOS_CORE"

# ------------------------------------------
# Step 1: Build aptos-node (Rust)
# ------------------------------------------
if [ "$SKIP_APTOS_BUILD" = false ]; then
    echo ""
    echo "[1/7] Building aptos-node (this may take a while)..."
    cd "$APTOS_CORE"
    cargo build --release --package aptos-node
    echo "      Built: $APTOS_NODE_BIN"
else
    echo ""
    echo "[1/7] Skipping aptos-node build (--skip-aptos-build)"
fi

if [ ! -f "$APTOS_NODE_BIN" ]; then
    echo "Error: aptos-node binary not found at $APTOS_NODE_BIN"
    echo "       Set APTOS_CORE env var or run without --skip-aptos-build."
    exit 1
fi

# ------------------------------------------
# Step 2: Build aptos CLI (Rust)
# ------------------------------------------
if [ "$SKIP_APTOS_BUILD" = false ]; then
    echo ""
    echo "[2/7] Building aptos CLI..."
    cd "$APTOS_CORE"
    cargo build --release --package aptos
    echo "      Built: $APTOS_CLI_BIN"
else
    echo ""
    echo "[2/7] Skipping aptos CLI build (--skip-aptos-build)"
fi

if [ ! -f "$APTOS_CLI_BIN" ]; then
    echo "Error: aptos CLI binary not found at $APTOS_CLI_BIN"
    echo "       Set APTOS_CORE env var or run without --skip-aptos-build."
    exit 1
fi

# ------------------------------------------
# Step 3: Build dstest Go binary
# ------------------------------------------
if [ "$SKIP_BUILD" = false ]; then
    echo ""
    echo "[3/7] Building dstest..."
    cd "$DSTEST_ROOT/cmd/dstest"
    go build -o dstest .
    echo "      Built: $DSTEST_BIN"
else
    echo ""
    echo "[3/7] Skipping dstest build (--skip-build)"
fi

if [ ! -f "$DSTEST_BIN" ]; then
    echo "Error: dstest binary not found at $DSTEST_BIN"
    exit 1
fi

# ------------------------------------------
# Step 4: Generate multi-node genesis
# ------------------------------------------
if [ "$SKIP_GENESIS" = false ]; then
    echo ""
    echo "[4/7] Generating multi-node genesis..."
    bash "$SCRIPT_DIR/gen_multinode_genesis.sh"
else
    echo ""
    echo "[4/7] Skipping genesis generation (--skip-genesis)"
fi

# ------------------------------------------
# Step 5: Update seed addresses
# ------------------------------------------
if [ "$SKIP_GENESIS" = false ]; then
    echo ""
    echo "[5/7] Updating seed addresses (seeds with role=Validator)..."
    "$PYTHON" "$SCRIPT_DIR/update_seed_addrs.py" "$APTOS_DIR"
else
    echo ""
    echo "[5/7] Skipping seed update (--skip-genesis)"
fi

# ------------------------------------------
# Step 6: Generate aptos.yml and clean leftover state
# ------------------------------------------
echo ""
echo "[6/7] Generating aptos.yml and cleaning previous run state..."

NUM_REPLICAS=3
cat > "$APTOS_DIR/aptos.yml" << YMLEOF
TestConfig:
  Name: aptos-test
  Experiments: 1
  Iterations: 1
  WaitDuration: 200
  StartupDuration: 300

SchedulerConfig:
  Type: "pct"
  Steps: 20
  Seed: 42
  Params: {"client_request_probability": 0.01, "d": 2}

NetworkConfig:
  BaseReplicaPort: 7000
  BaseInterceptorPort: 10000
  Protocol: "tcp"
  MessageType: TCP

FaultConfig:
  Faults: []

ProcessConfig:
  NumReplicas: $NUM_REPLICAS
  Timeout: 300
  OutputDir: output
  ReplicaScript: aptos/aptos_server.sh
  ClientScripts: []
  CleanScript: aptos/aptos_clean.sh
  ReplicaParams:
YMLEOF

for i in $(seq 0 $((NUM_REPLICAS - 1))); do
    echo "    - \"$CONFIGS_DIR/node$i\"" >> "$APTOS_DIR/aptos.yml"
done

bash "$SCRIPT_DIR/aptos_clean.sh" "$CONFIGS_DIR" 2>/dev/null || true

# ------------------------------------------
# Step 7: Run dstest
# ------------------------------------------
echo ""
echo "[7/7] Running dstest..."
echo "      Config: $APTOS_DIR/aptos.yml"
echo ""
cd "$DSTEST_ROOT/cmd/dstest"
./dstest run -c "$APTOS_DIR/aptos.yml"

echo ""
echo "=========================================="
echo "  Test complete!"
echo "=========================================="
