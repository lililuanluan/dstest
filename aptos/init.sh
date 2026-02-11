#!/bin/bash
# Initialize Aptos testnet for DSTest integration
#
# This script:
# 1. Generates multi-node Aptos configurations
# 2. Patches them to use DSTest interceptor ports
# 3. Sets up the directory structure for running with dstest
#
# Usage:
#   ./init.sh [num_nodes] [aptos_core_path]
#
# Args:
#   num_nodes: Number of nodes (default: 3)
#   aptos_core_path: Path to aptos-core repository (default: /home/luanli/aptos)

set -e

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
NUM_NODES="${1:-3}"
APTOS_CORE_PATH="${2:-/home/luanli/aptos}"
CONFIG_BASE_DIR="$SCRIPT_DIR/configs"
OUTPUT_DIR="$SCRIPT_DIR"

echo "=========================================="
echo "Aptos DSTest Integration - Initialization"
echo "=========================================="
echo ""
echo "Parameters:"
echo "  Number of Nodes: $NUM_NODES"
echo "  Aptos Core Path: $APTOS_CORE_PATH"
echo "  Config Output: $CONFIG_BASE_DIR"
echo ""

# Check if aptos-core exists
if [ ! -d "$APTOS_CORE_PATH" ]; then
    echo "[-] Aptos core directory not found: $APTOS_CORE_PATH"
    echo "[*] Please provide the path to aptos-core as the second argument"
    exit 1
fi

# Create config directory
mkdir -p "$CONFIG_BASE_DIR"

# Check if generate_aptos_config.py exists
if [ ! -f "$SCRIPT_DIR/generate_aptos_config.py" ]; then
    echo "[-] generate_aptos_config.py not found in $SCRIPT_DIR"
    exit 1
fi

# Make scripts executable
chmod +x "$SCRIPT_DIR"/*.sh

echo "[1/3] Running configuration generator..."
python3 "$SCRIPT_DIR/generate_aptos_config.py" \
    --output-dir "$CONFIG_BASE_DIR" \
    --num-nodes "$NUM_NODES" \
    --base-replica-port 7000 \
    --base-interceptor-port 10000 \
    --aptos-core-path "$APTOS_CORE_PATH"

echo ""
echo "[2/3] Verifying generated configurations..."
for i in $(seq 0 $((NUM_NODES - 1))); do
    if [ -f "$CONFIG_BASE_DIR/node$i/node.yaml" ]; then
        echo "[+] Config for node $i: $CONFIG_BASE_DIR/node$i/node.yaml"
    else
        echo "[-] Missing config for node $i"
    fi
done

echo ""
echo "[3/3] Configuration ready for DSTest"
echo ""
echo "Next steps:"
echo "1. Run dstest with the Aptos configuration:"
echo "   cd /home/luanli/dstest"
echo "   ./cmd/dstest/dstest run -c aptos/aptos.yml"
echo ""
echo "2. Monitor node logs:"
for i in $(seq 0 $((NUM_NODES - 1))); do
    echo "   tail -f $CONFIG_BASE_DIR/node$i/aptos_node.log"
done
echo ""
echo "[+] Initialization complete!"
