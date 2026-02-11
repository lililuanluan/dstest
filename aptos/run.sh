#!/bin/bash
#
# Aptos 3-Node Consensus Test via DSTest
#
# This script orchestrates the full pipeline:
#   1. Build the dstest binary (Go)
#   2. Generate multi-node genesis (keys, genesis.blob, node configs)
#   3. Update seed addresses with correct Noise protocol format and Validator role
#   4. Clean any leftover state from previous runs
#   5. Run dstest with the Aptos configuration
#
# Usage:
#   ./run.sh                     # Full run (build + genesis + test)
#   ./run.sh --skip-build        # Skip Go build
#   ./run.sh --skip-genesis      # Skip genesis generation (reuse existing configs)
#   ./run.sh --skip-build --skip-genesis  # Only clean + run
#
set -e

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
DSTEST_ROOT="$(cd "$SCRIPT_DIR/.." && pwd)"
DSTEST_BIN="$DSTEST_ROOT/cmd/dstest/dstest"
CONFIG_FILE="$SCRIPT_DIR/aptos.yml"

rm -rf $DSTEST_ROOT/output/

SKIP_BUILD=false
SKIP_GENESIS=false

for arg in "$@"; do
    case "$arg" in
        --skip-build)   SKIP_BUILD=true ;;
        --skip-genesis) SKIP_GENESIS=true ;;
        --help|-h)
            echo "Usage: $0 [--skip-build] [--skip-genesis]"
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

# ------------------------------------------
# Step 1: Build dstest Go binary
# ------------------------------------------
if [ "$SKIP_BUILD" = false ]; then
    echo ""
    echo "[1/5] Building dstest..."
    cd "$DSTEST_ROOT/cmd/dstest"
    go build -o dstest .
    echo "      Built: $DSTEST_BIN"
else
    echo ""
    echo "[1/5] Skipping build (--skip-build)"
fi

if [ ! -f "$DSTEST_BIN" ]; then
    echo "Error: dstest binary not found at $DSTEST_BIN"
    exit 1
fi

# ------------------------------------------
# Step 2: Generate multi-node genesis
# ------------------------------------------
if [ "$SKIP_GENESIS" = false ]; then
    echo ""
    echo "[2/5] Generating multi-node genesis..."
    bash "$SCRIPT_DIR/gen_multinode_genesis.sh"
else
    echo ""
    echo "[2/5] Skipping genesis generation (--skip-genesis)"
fi

# ------------------------------------------
# Step 3: Update seed addresses
# ------------------------------------------
if [ "$SKIP_GENESIS" = false ]; then
    echo ""
    echo "[3/5] Updating seed addresses (seeds with role=Validator)..."
    /home/luanli/dstest/.venv/bin/python3 "$SCRIPT_DIR/update_seed_addrs.py"
else
    echo ""
    echo "[3/5] Skipping seed update (--skip-genesis)"
fi

# ------------------------------------------
# Step 4: Clean leftover state
# ------------------------------------------
echo ""
echo "[4/5] Cleaning previous run state..."
bash "$SCRIPT_DIR/aptos_clean.sh" "$SCRIPT_DIR/configs" 2>/dev/null || true

# ------------------------------------------
# Step 5: Run dstest
# ------------------------------------------
echo ""
echo "[5/5] Running dstest..."
echo "      Config: $CONFIG_FILE"
echo ""
cd "$DSTEST_ROOT/cmd/dstest"
./dstest run -c "$CONFIG_FILE"

echo ""
echo "=========================================="
echo "  Test complete!"
echo "=========================================="
