#!/bin/bash
# Cleanup Aptos nodes and test environment
#
# Usage:
#   aptos_clean.sh [config_base_dir]
#
# Args:
#   config_base_dir: Base directory containing node0, node1, etc (default: configs)

set -e

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
CONFIG_BASE="${1:-$SCRIPT_DIR/configs}"

if [ ! -d "$CONFIG_BASE" ]; then
    echo "[-] Config base directory not found: $CONFIG_BASE"
    exit 1
fi

echo "[*] Cleaning up Aptos node environment..."

# Kill any running aptos-node processes
echo "[*] Killing any running aptos-node processes..."
pkill -f "aptos-node" || true
pkill -f "cargo.*aptos-node" || true

# Remove data directories and runtime state
for node_dir in "$CONFIG_BASE"/node*; do
    if [ -d "$node_dir" ]; then
        if [ -d "$node_dir/data" ]; then
            echo "[*] Removing $node_dir/data"
            rm -rf "$node_dir/data"
        fi
        
        # Clean up secure storage (stale state causes errors on restart)
        if [ -f "$node_dir/secure_storage.json" ]; then
            echo "[*] Removing $node_dir/secure_storage.json"
            rm -f "$node_dir/secure_storage.json"
        fi

        # Clean up log file
        if [ -f "$node_dir/aptos_node.log" ]; then
            echo "[*] Removing $node_dir/aptos_node.log"
            rm -f "$node_dir/aptos_node.log"
        fi
    fi
done

# Remove any temp files in /tmp related to aptos
echo "[*] Cleaning /tmp/aptos* directories..."
rm -rf /tmp/aptos* 2>/dev/null || true

echo "[+] Cleanup complete"
