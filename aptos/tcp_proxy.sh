#!/bin/bash
# Simple TCP proxy using socat
# Usage: tcp_proxy.sh <local_port> <remote_host> <remote_port>

LOCAL_PORT=$1
REMOTE_HOST=${2:-127.0.0.1}
REMOTE_PORT=$3

if [ -z "$LOCAL_PORT" ] || [ -z "$REMOTE_PORT" ]; then
    echo "Usage: tcp_proxy.sh <local_port> <remote_host> <remote_port>"
    exit 1
fi

echo "[*] Starting TCP proxy: $LOCAL_PORT -> $REMOTE_HOST:$REMOTE_PORT"

# Use socat if available, otherwise use netcat
if command -v socat &> /dev/null; then
    socat TCP-LISTEN:$LOCAL_PORT,reuseaddr,fork TCP:$REMOTE_HOST:$REMOTE_PORT
elif command -v nc &> /dev/null; then
    # netcat doesn't support fork, so we use a loop
    while true; do
        nc -l -p $LOCAL_PORT -e /bin/bash -c "cat <> /dev/tcp/$REMOTE_HOST/$REMOTE_PORT"
    done
else
    echo "[-] socat or nc not found. Install socat: sudo apt-get install socat"
    exit 1
fi
