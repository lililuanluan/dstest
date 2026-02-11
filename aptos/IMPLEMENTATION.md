# Aptos DSTest Integration - Implementation Summary

## Overview

成功实现了 **策略 A**：使用 DSTest 的网络拦截器来测试 Aptos 区块链的分布式共识协议。

## Architecture

```
┌────────────────────────────────────────────────────────────┐
│                    DSTest Framework                        │
│  ┌─────────────────────────────────────────────────────┐  │
│  │ Scheduler (PCT)                                     │  │
│  │ - 控制消息发送顺序                                 │  │
│  │ - 决定消息延迟、丢弃或转发                         │  │
│  │ - 可以注入故障 (crash, isolation)                  │  │
│  └─────────────────────────────────────────────────────┘  │
│              ↓ 通过 NetworkManager 控制 ↓                  │
│  ┌─────────────────────────────────────────────────────┐  │
│  │ NetworkManager + TCP Interceptors                   │  │
│  │ - 在 TCP 层拦截所有节点间通信                      │  │
│  │ - 消息队列存储待转发的消息                         │  │
│  │ - Interceptor ports: 10000-10005                    │  │
│  └─────────────────────────────────────────────────────┘  │
└────────────────────────────────────────────────────────────┘
         ↕ 通过修改的 node.yaml 配置连接 ↕
    ┌──────────┐  ┌──────────┐  ┌──────────┐
    │ Aptos    │  │ Aptos    │  │ Aptos    │
    │ Node 0   │  │ Node 1   │  │ Node 2   │
    │ :7000    │  │ :7001    │  │ :7002    │
    └──────────┘  └──────────┘  └──────────┘
```

## File Structure

```
/home/luanli/dstest/aptos/
├── README.md                      # 完整文档
├── IMPLEMENTATION.md              # 本文件
├── quickstart.sh                  # 快速启动脚本
├── init.sh                        # 初始化脚本（可选）
├── generate_aptos_config.py       # 配置生成和修改工具
├── aptos_server.sh                # 启动单个节点脚本
├── aptos_client.sh                # 客户端交互脚本
├── aptos_clean.sh                 # 清理脚本
├── aptos.yml                      # DSTest 配置（指向本目录脚本）
└── configs/
    ├── node0/
    │   ├── node.yaml              # 修改后的配置（指向拦截器端口）
    │   └── data/                  # 节点数据目录
    ├── node1/
    │   ├── node.yaml
    │   └── data/
    └── node2/
        ├── node.yaml
        └── data/
```

## Key Implementation Details

### 1. Configuration Generation (`generate_aptos_config.py`)

**功能**：生成并修改 Aptos 节点配置以支持 DSTest 拦截

```python
class AptosConfigGenerator:
    def calculate_interceptor_port(sender_id, receiver_id):
        # 为每对节点计算拦截器端口
        # ID = sender * N + receiver (跳过 sender == receiver)
        return base_interceptor_port + ID
    
    def patch_peer_addresses():
        # 修改每个节点的 node.yaml：
        # 1. listen_addr: 127.0.0.1:7000+node_id
        # 2. peers[*].address: 127.0.0.1:<interceptor_port>
```

**Port Mapping (N=3)**:
```
Node 0 (listen on 7000):
  -> Node 1: 127.0.0.1:10001
  -> Node 2: 127.0.0.1:10002

Node 1 (listen on 7001):
  -> Node 0: 127.0.0.1:10003
  -> Node 2: 127.0.0.1:10005

Node 2 (listen on 7002):
  -> Node 0: 127.0.0.1:10006
  -> Node 1: 127.0.0.1:10007
```

### 2. Node Startup (`aptos_server.sh`)

**流程**：
```bash
1. 接收参数：config_dir（包含 node.yaml 的目录）
2. 验证 node.yaml 存在
3. 创建数据目录
4. 启动 aptos-node --config <config_dir>/node.yaml
   - 节点读取自己的监听端口（如 7000）
   - 节点读取对等节点地址指向拦截器（如 127.0.0.1:10001）
   - 节点尝试连接到对等地址，连接被拦截器捕获
```

### 3. Message Flow

当 Node0 向 Node1 发送消息时：

```
1. Node0 创建到 127.0.0.1:10001 的连接
   ↓
2. DSTest 的 TCPInterceptor（监听 10001）接收连接
   ↓
3. NetworkManager 将消息放入消息队列
   ↓
4. Scheduler (PCT) 决定：发送、延迟、丢弃或损坏
   ↓
5. NetworkManager 根据决策转发消息
   ↓
6. Node1 通过 127.0.0.1:7001 接收消息
   ↓
7. DSTest 记录执行序列到 schedule.log
```

### 4. Configuration Patching Details

**原始 node.yaml 结构**（生成后）：
```yaml
base:
  data_dir: configs/node0/data
  role: Validator
  waypoint: 0:0000...
server:
  listen_addr: 127.0.0.1:7000
  port: 7000
peers:
  node1:
    address: 127.0.0.1:10003      # 修改后指向拦截器
    port: 10003
  node2:
    address: 127.0.0.1:10006      # 修改后指向拦截器
    port: 10006
```

**关键修改**：
- `server.listen_addr`: 保持为各节点的唯一端口 (7000, 7001, 7002)
- `peers[*].address`: 从实际节点端口改为对应的拦截器端口
  - Node A 要连到 Node B 时，使用 interceptor_port(A, B)
  - 这样所有 A->B 的流量都被拦截器捕获

## DSTest Configuration (`aptos.yml`)

```yaml
TestConfig:
  Name: aptos-test              # 输出目录前缀
  Experiments: 1                # 实验次数
  Iterations: 2                 # 每个实验的迭代次数
  WaitDuration: 100             # 步骤间隔 (ms)
  StartupDuration: 15           # 节点启动等待时间 (s)

SchedulerConfig:
  Type: "pct"                   # PCT (概率并发测试)
  Steps: 20                     # 每次迭代的调度步数
  Params:
    client_request_probability: 0.01
    d: 2                        # PCT 参数

NetworkConfig:
  BaseReplicaPort: 7000         # 节点监听基础端口
  BaseInterceptorPort: 10000    # 拦截器基础端口
  Protocol: "tcp"               # TCP 层拦截

ProcessConfig:
  NumReplicas: 3                # 3 个 Aptos 节点
  Timeout: 30                   # 节点超时 (s)
  ReplicaScript: aptos/aptos_server.sh
  CleanScript: aptos/aptos_clean.sh
  ReplicaParams:
    - "aptos/configs/node0"
    - "aptos/configs/node1"
    - "aptos/configs/node2"
```

## Usage Flow

### 快速开始（3 步）

```bash
# 1. 生成配置
cd /home/luanli/dstest/aptos
python3 generate_aptos_config.py \
    --output-dir configs \
    --num-nodes 3 \
    --aptos-core-path /home/luanli/aptos

# 2. 验证配置已生成
ls -la configs/node{0,1,2}/node.yaml

# 3. 运行 DSTest
cd /home/luanli/dstest
./cmd/dstest/dstest run -c aptos/aptos.yml
```

### 或使用快速启动脚本

```bash
cd /home/luanli/dstest/aptos
./quickstart.sh all          # 自动执行所有步骤
# 或
./quickstart.sh 1            # 仅生成配置
./quickstart.sh 2            # 仅构建 dstest
./quickstart.sh 3            # 仅运行 dstest
./quickstart.sh 4            # 仅清理
```

## Interceptor Port Calculation Algorithm

```python
def interceptor_id(sender_id: int, receiver_id: int, N: int) -> int:
    """
    Calculate interceptor ID for message from sender to receiver.
    
    DSTest creates N * (N-1) interceptors for N nodes.
    Each interceptor is identified by a unique ID.
    """
    if sender_id == receiver_id:
        raise ValueError("Cannot intercept same-node communication")
    
    # Linear mapping: id = sender * N + receiver
    # This ensures unique IDs for each (sender, receiver) pair
    return sender_id * N + receiver_id

def interceptor_port(sender_id: int, receiver_id: int, 
                     N: int, base_port: int = 10000) -> int:
    """Calculate the TCP port for an interceptor."""
    return base_port + interceptor_id(sender_id, receiver_id, N)
```

**示例（N=3）**：
```
sender=0, receiver=1: id = 0*3 + 1 = 1   → port 10001
sender=0, receiver=2: id = 0*3 + 2 = 2   → port 10002
sender=1, receiver=0: id = 1*3 + 0 = 3   → port 10003
sender=1, receiver=2: id = 1*3 + 2 = 5   → port 10005
sender=2, receiver=0: id = 2*3 + 0 = 6   → port 10006
sender=2, receiver=1: id = 2*3 + 1 = 7   → port 10007
```

## Why This Works

### 1. Transparent TCP Proxy

DSTest 的 TCPInterceptor 是一个 TCP 层的代理：
- 接收连接请求
- 将所有字节转发到目标节点
- Aptos 的所有协议（包括 TLS/mTLS）完全不知道代理的存在
- 从应用层看，就像直接连接到对方一样

### 2. No Protocol Knowledge Required

不需要理解 Aptos 的具体协议：
- Aptos 使用自定义二进制协议
- TCP 代理不需要解析协议
- 只需转发字节流

### 3. Control Point for Testing

通过拦截所有网络消息，DSTest 能够：
- **控制消息顺序**：Scheduler 决定哪条消息先发送
- **模拟故障**：延迟、丢弃或损坏消息
- **实现隔离**：不转发来自特定节点的所有消息
- **记录执行**：保存所有消息序列供重放或分析

## Generated Artifacts

运行完成后，在 `/home/luanli/dstest/output/` 中会生成：

```
output/aptos-test_pct_0/           # 迭代 0 的输出
├── schedule.log                   # 执行的消息序列
├── stdout_0.log                   # Node 0 的标准输出
├── stdout_1.log                   # Node 1 的标准输出
├── stdout_2.log                   # Node 2 的标准输出
├── stderr_0.log                   # Node 0 的错误输出
├── stderr_1.log                   # Node 1 的错误输出
└── stderr_2.log                   # Node 2 的错误输出

aptos-test_pct_1/                 # 迭代 1 的输出
└── [same structure]
```

如果发现 bug（进程异常或超时），输出目录会被保留用于调试。

## Integration Advantages

### vs. 原生 Aptos testnet

- ✅ 精确控制消息顺序
- ✅ 可重现的分布式 bug
- ✅ 自动故障注入
- ✅ 无需修改 Aptos 源码

### vs. 模拟网络延迟

- ✅ 确定性（可重放）
- ✅ 覆盖范围更广（所有消息顺序）
- ✅ 自动化分析（不需要人工调试）

## Future Extensions

### 1. Client Requests

实现 `aptos_client.sh` 以提交事务：
```bash
# 发送交易到特定节点
curl -X POST http://127.0.0.1:8080/v1/transactions \
  -H "Content-Type: application/json" \
  -d '{...}'
```

在 `aptos.yml` 中启用：
```yaml
ClientScripts:
  - aptos/aptos_client.sh
```

### 2. Fault Injection

向 `aptos.yml` 添加故障配置：
```yaml
FaultConfig:
  Faults:
    - Type: crash
      Params:
        node: 0
    - Type: node_isolation
      Params:
        node: 1
```

### 3. Different Schedulers

尝试不同的调度策略：
```yaml
SchedulerConfig:
  Type: "random"    # 随机消息顺序
  Type: "ql"        # Q-Learning 优化
  Type: "replay"    # 重放之前的轨迹
```

## Troubleshooting

### 问题：节点无法启动

检查日志：
```bash
tail -f aptos/configs/node0/aptos_node.log
```

常见原因：
- Aptos 二进制不可用（检查 `APTOS_NODE_BIN` 环境变量）
- `node.yaml` 损坏（检查 YAML 语法）
- 端口已被占用（检查 `lsof -i :7000-7002, :10000-10005`）

### 问题：消息未被拦截

验证拦截器是否在运行：
```bash
lsof -i :10000-10007
ss -tlnp | grep 100[0-7]
```

检查 dstest 输出：
```bash
cat output/aptos-test_pct_0/stdout_0.log
```

### 问题：配置修改错误

验证生成的配置：
```bash
cat aptos/configs/node0/node.yaml
# 检查：
# 1. server.listen_addr: 127.0.0.1:7000
# 2. peers.node1.address: 127.0.0.1:10001 (不是 7001)
# 3. peers.node2.address: 127.0.0.1:10002 (不是 7002)
```

## References

- **DSTest 架构**：`/home/luanli/dstest/DSTEST_ARCHITECTURE_ANALYSIS.md`
- **Aptos 文档**：`/home/luanli/aptos-core/README.md`
- **Ratis 集成**：`/home/luanli/dstest/configs/ratis.yml` (参考实现)
- **本项目文档**：`/home/luanli/dstest/aptos/README.md`

---

**Status**: ✅ 策略 A 完全实现，配置已生成，准备运行测试

**Next Step**: 运行 `cd /home/luanli/dstest && ./cmd/dstest/dstest run -c aptos/aptos.yml`
