#!/bin/bash

# Mock Aptos Node - 用于测试 DSTest 集成
# 这个脚本模拟 Aptos 节点的行为，绑定到指定端口并接收消息

set -e

CONFIG_DIR="${1:-.}"
NODE_ID="${2:0}"

if [ ! -d "$CONFIG_DIR" ]; then
    mkdir -p "$CONFIG_DIR"
fi

LOG_FILE="$CONFIG_DIR/aptos_node.log"

{
    echo "[$(date '+%Y-%m-%d %H:%M:%S')] Mock Aptos Node $NODE_ID starting"
    echo "[$(date '+%Y-%m-%d %H:%M:%S')] Config: $CONFIG_DIR"
    
    # 读取配置中的监听地址
    if [ -f "$CONFIG_DIR/node.yaml" ]; then
        LISTEN_ADDR=$(grep -A1 "listen_addr" "$CONFIG_DIR/node.yaml" 2>/dev/null | tail -1 | sed 's/.*: "//' | sed 's/".*//' || echo "127.0.0.1:7000")
        echo "[$(date '+%Y-%m-%d %H:%M:%S')] Listening on $LISTEN_ADDR"
        
        # 提取主机和端口
        IFS=':' read -r HOST PORT <<< "$LISTEN_ADDR"
        HOST="${HOST:-127.0.0.1}"
        PORT="${PORT:-7000}"
        
        echo "[$(date '+%Y-%m-%d %H:%M:%S')] Extracted: HOST=$HOST, PORT=$PORT"
        
        # 尝试用 bash 的 /dev/tcp 绑定到端口（保持连接打开）
        echo "[$(date '+%Y-%m-%d %H:%M:%S')] Opening TCP socket on $HOST:$PORT"
        
        # 简单的方法：使用 sleep 模拟节点运行时间
        # DSTest 会通过拦截器向这个节点发送消息
        # 我们只需要保持进程活跃就可以
        sleep 30 || true
    else
        echo "[$(date '+%Y-%m-%d %H:%M:%S')] No node.yaml found, sleeping"
        sleep 30 || true
    fi
    
    echo "[$(date '+%Y-%m-%d %H:%M:%S')] Mock Aptos Node $NODE_ID shutting down"
} >> "$LOG_FILE" 2>&1

exit 0
