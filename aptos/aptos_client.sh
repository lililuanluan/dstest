#!/bin/bash
# Send a test transaction to an Aptos node
#
# Usage:
#   aptos_client.sh <node_api_url> [operation]
#
# Args:
#   node_api_url: REST API endpoint (e.g., http://127.0.0.1:8080)
#   operation: Operation to perform (default: health_check)

set -e

API_URL="${1:-http://127.0.0.1:8080}"
OPERATION="${2:-health_check}"

echo "[*] Sending request to Aptos node at: $API_URL"

case "$OPERATION" in
    health_check)
        echo "[*] Checking node health..."
        curl -s -X GET "$API_URL/v1/-/healthy" -H "Content-Type: application/json" | jq . || echo "Health check failed or node not ready"
        ;;
    
    get_ledger)
        echo "[*] Getting ledger info..."
        curl -s -X GET "$API_URL/v1" -H "Content-Type: application/json" | jq . || echo "Failed to get ledger info"
        ;;
    
    *)
        echo "[-] Unknown operation: $OPERATION"
        echo "Available operations: health_check, get_ledger"
        exit 1
        ;;
esac

echo "[+] Request complete"
