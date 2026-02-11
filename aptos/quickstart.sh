#!/bin/bash
# Quick start script for Aptos DSTest integration
#
# This script demonstrates how to run Aptos with DSTest
#
# Usage:
#   ./quickstart.sh [step]
#
# Steps:
#   1 - Generate configurations
#   2 - Build dstest
#   3 - Run dstest with Aptos
#   4 - Clean up
#   all - Run all steps (default)

set -e

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
DSTEST_ROOT="$(cd "$SCRIPT_DIR/.." && pwd)"
APTOS_CORE_PATH="${APTOS_CORE_PATH:-/home/luanli/aptos}"

STEP="${1:-all}"

echo ""
echo "=========================================="
echo "   Aptos + DSTest Quick Start"
echo "=========================================="
echo ""

# Step 1: Generate configurations
if [ "$STEP" = "1" ] || [ "$STEP" = "all" ]; then
    echo "[1/4] Generating Aptos configurations..."
    cd "$SCRIPT_DIR"
    source "$DSTEST_ROOT/.venv/bin/activate"
    python3 generate_aptos_config.py \
        --output-dir configs \
        --num-nodes 3 \
        --base-replica-port 7000 \
        --base-interceptor-port 10000 \
        --aptos-core-path "$APTOS_CORE_PATH"
    echo "[+] Configurations generated in: $SCRIPT_DIR/configs"
    echo ""
fi

# Step 2: Build dstest
if [ "$STEP" = "2" ] || [ "$STEP" = "all" ]; then
    echo "[2/4] Building dstest..."
    cd "$DSTEST_ROOT"
    if [ ! -f "cmd/dstest/dstest" ]; then
        echo "[*] Building Go binary..."
        go build -o cmd/dstest/dstest cmd/dstest/main.go
    else
        echo "[+] dstest binary already exists"
    fi
    echo ""
fi

# Step 3: Run dstest
if [ "$STEP" = "3" ] || [ "$STEP" = "all" ]; then
    echo "[3/4] Running dstest with Aptos configuration..."
    cd "$DSTEST_ROOT"
    
    # Check if config exists
    if [ ! -f "aptos/aptos.yml" ]; then
        echo "[-] aptos.yml not found!"
        exit 1
    fi
    
    echo "[*] DSTest configuration: aptos/aptos.yml"
    echo "[*] Output will be saved to: $DSTEST_ROOT/output/"
    echo ""
    echo "==== DSTest Run ====="
    
    # Run dstest
    if [ -f "cmd/dstest/dstest" ]; then
        ./cmd/dstest/dstest run -c aptos/aptos.yml
    else
        echo "[-] dstest binary not found. Run step 2 first."
        exit 1
    fi
    echo ""
fi

# Step 4: Clean up
if [ "$STEP" = "4" ]; then
    echo "[4/4] Cleaning up..."
    cd "$SCRIPT_DIR"
    ./aptos_clean.sh configs
    echo "[+] Cleanup complete"
    echo ""
fi

echo "=========================================="
if [ "$STEP" = "all" ]; then
    echo "[+] Quick start complete!"
    echo ""
    echo "Next steps:"
    echo "1. Check output in: $DSTEST_ROOT/output/"
    echo "2. View schedules: cat $DSTEST_ROOT/output/aptos-test_pct_*/schedule.log"
    echo "3. View logs: tail -f $SCRIPT_DIR/configs/node*/aptos_node.log"
    echo "4. Clean up: ./aptos_clean.sh configs"
else
    echo "[+] Step $STEP complete"
fi
echo "=========================================="
echo ""
