#!/bin/bash
# Start an Aptos node with the given configuration

set -e

CONFIG_DIR="${1:-.}"

if [ ! -d "$CONFIG_DIR" ]; then
    echo "[-] Config directory not found: $CONFIG_DIR" >&2
    exit 1
fi

if [ ! -f "$CONFIG_DIR/node.yaml" ]; then
    echo "[-] node.yaml not found in $CONFIG_DIR" >&2
    exit 1
fi

mkdir -p "$CONFIG_DIR/data"

# Start the node - stdout/stderr go to dstest's capture files
exec /home/luanli/aptos-core/target/release/aptos-node --config "$CONFIG_DIR/node.yaml"
