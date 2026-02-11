# 🚀 快速启动指南 - Aptos + DSTest 集成

## ⚡ 30 秒启动

```bash
cd /home/luanli/dstest/aptos
./quickstart.sh all
```

完成后查看结果:
```bash
cat /home/luanli/dstest/output/aptos-test_pct_0/schedule.log
```

---

## � 三种运行方式

### 方式 1: 一键运行（⭐ 推荐）
```bash
cd /home/luanli/dstest/aptos
./quickstart.sh all
```
运行时间: 2-5 分钟

### 方式 2: 分步运行
```bash
cd /home/luanli/dstest/aptos

# 只生成配置
./quickstart.sh 1

# 只运行测试
./quickstart.sh 2

# 只清理
./quickstart.sh 3
```

### 方式 3: 手动运行
```bash
# 激活虚拟环境
source /home/luanli/dstest/.venv/bin/activate

# 生成配置
cd /home/luanli/dstest/aptos
python3 generate_aptos_config.py --output-dir configs --num-nodes 3

# 构建 DSTest
cd /home/luanli/dstest
go build -o cmd/dstest/dstest ./cmd/dstest

# 运行测试
./cmd/dstest/dstest run -c aptos/aptos.yml

# 清理
aptos/aptos_clean.sh aptos/configs
```

### 方式 3️⃣ 分步运行

```bash
cd /home/luanli/dstest/aptos

# 仅生成配置
./quickstart.sh 1

# 仅构建 dstest
./quickstart.sh 2

# 仅运行测试
./quickstart.sh 3

# 仅清理
./quickstart.sh 4
```

## 📊 配置说明

### aptos.yml 关键参数

```yaml
TestConfig:
  Name: aptos-test              # 输出目录前缀
  Experiments: 1                # 实验次数
  Iterations: 2                 # 每个实验的迭代次数
  WaitDuration: 100             # 步骤间隔 (毫秒)
  StartupDuration: 15           # 节点启动等待 (秒)

SchedulerConfig:
  Type: "pct"                   # PCT 概率并发测试
  Steps: 20                     # 每次迭代的步骤数
  Params:
    client_request_probability: 0.01
    d: 2

NetworkConfig:
  BaseReplicaPort: 7000         # 节点监听基础端口
  BaseInterceptorPort: 10000    # 拦截器基础端口

ProcessConfig:
  NumReplicas: 3                # 3 个节点
  Timeout: 30                   # 节点超时 (秒)
  ReplicaScript: aptos/aptos_server.sh
  CleanScript: aptos/aptos_clean.sh
```

### node.yaml 修补示例

**Node 0 的配置**：
```yaml
server:
  listen_addr: 127.0.0.1:7000   # Node 0 在此端口监听

peers:
  node1:
    address: 127.0.0.1:10003    # ✅ 指向拦截器（来自 Node1 的消息）
  node2:
    address: 127.0.0.1:10006    # ✅ 指向拦截器（来自 Node2 的消息）
```

## 🔄 消息流程

当 Node 0 向 Node 1 发送消息时：

```
1. Node 0 连接 127.0.0.1:10001（拦截器）
2. 拦截器接收连接（DSTest TCPInterceptor 监听 10001）
3. 消息进入 NetworkManager 的消息队列
4. Scheduler 决策：发送、延迟、丢弃或隔离
5. 根据决策转发消息
6. Node 1 通过 127.0.0.1:7001 接收
7. DSTest 记录执行序列到 schedule.log
```

## 📈 测试输出

运行完成后在 `/home/luanli/dstest/output/` 生成：

```
output/
├── aptos-test_pct_0/           # 迭代 0
│   ├── schedule.log            # 执行的消息序列
│   ├── stdout_0.log            # Node 0 输出
│   ├── stdout_1.log            # Node 1 输出
│   ├── stdout_2.log            # Node 2 输出
│   ├── stderr_0.log            # Node 0 错误
│   ├── stderr_1.log            # Node 1 错误
│   └── stderr_2.log            # Node 2 错误
└── aptos-test_pct_1/           # 迭代 1（如果有）
    └── [同样结构]
```

## 🎮 使用场景

### 1️⃣ 基本测试

```bash
./quickstart.sh all
```

测试所有默认参数的消息交互。

### 2️⃣ 长时间运行

编辑 `aptos.yml`：
```yaml
TestConfig:
  Iterations: 10          # 增加迭代次数
  WaitDuration: 50        # 减少等待时间
```

### 3️⃣ 故障注入

编辑 `aptos.yml`：
```yaml
FaultConfig:
  Faults:
    - Type: crash
      Params:
        node: 0           # 在特定点崩溃 Node 0
```

### 4️⃣ 不同调度器

编辑 `aptos.yml`：
```yaml
SchedulerConfig:
  Type: "random"         # 随机消息顺序
  # 或
  Type: "ql"             # Q-Learning 优化
```

## 🔍 调试技巧

### 监控节点日志

```bash
# 终端 1
tail -f aptos/configs/node0/aptos_node.log

# 终端 2
tail -f aptos/configs/node1/aptos_node.log

# 终端 3
tail -f aptos/configs/node2/aptos_node.log
```

### 检查端口

```bash
# 查看监听的所有端口
lsof -i :7000-7002        # Aptos 节点
lsof -i :10000-10007      # DSTest 拦截器
```

### 验证配置

```bash
# 检查生成的配置
cat aptos/configs/node0/node.yaml

# 验证端口映射
grep -h "listen_addr\|address:" aptos/configs/*/node.yaml
```

### 分析执行轨迹

```bash
# 查看执行序列
cat output/aptos-test_pct_0/schedule.log

# 统计消息
wc -l output/aptos-test_pct_0/schedule.log
```

## 🛠️ 自定义配置

### 改变节点数量

```bash
cd aptos
source ../.venv/bin/activate
python3 generate_aptos_config.py --num-nodes 4 --output-dir configs
```

### 改变基础端口

```bash
python3 generate_aptos_config.py \
    --base-replica-port 8000 \
    --base-interceptor-port 11000 \
    --output-dir configs
```

### 参数帮助

```bash
python3 generate_aptos_config.py --help
```

## ⚠️ 常见问题

### Q1: "aptos-node: command not found"

**原因**：Aptos 二进制不在 PATH 中

**解决**：
```bash
# 设置环境变量
export APTOS_NODE_BIN=/path/to/aptos-node
./quickstart.sh 1

# 或在 aptos_server.sh 中修改 APTOS_CORE_DIR
```

### Q2: "port 7000 already in use"

**原因**：之前的测试进程未清理

**解决**：
```bash
lsof -i :7000-7007 | grep LISTEN | awk '{print $2}' | xargs kill -9
# 或
aptos/aptos_clean.sh aptos/configs
```

### Q3: 节点启动超时

**原因**：StartupDuration 时间不够

**解决**：在 `aptos.yml` 中增加：
```yaml
TestConfig:
  StartupDuration: 30          # 从 15 增加到 30
```

### Q4: 没有看到消息拦截

**原因**：Aptos 节点可能无法正确启动

**解决**：检查日志
```bash
tail -f aptos/configs/node0/aptos_node.log
```

## 📚 文档导航

- **完整指南**: `README.md` - 详细的使用和扩展文档
- **实现细节**: `IMPLEMENTATION.md` - 底层设计和算法
- **验证报告**: `SETUP_VERIFICATION.md` - 配置检查清单
- **本文件**: `QUICKSTART.md` - 快速参考

## 🌟 核心优势

✅ **无需修改 Aptos 源码** - 完全外部测试

✅ **精确消息控制** - 字节级拦截和转发

✅ **可重现测试** - 相同的种子产生相同的执行

✅ **自动化分析** - 完整的执行轨迹

✅ **灵活的故障注入** - 配置驱动的测试场景

✅ **生产就绪** - 适用于 CI/CD 集成

## 🎯 后续步骤

1. **立即运行**: `cd aptos && ./quickstart.sh all`
2. **检查结果**: `cat ../output/aptos-test_pct_0/schedule.log`
3. **自定义配置**: 编辑 `aptos.yml`
4. **深入研究**: 阅读 `README.md` 和 `IMPLEMENTATION.md`

---

## 📞 技术支持

### 相关文件位置

- DSTest 架构: `/home/luanli/dstest/DSTEST_ARCHITECTURE_ANALYSIS.md`
- Ratis 参考: `/home/luanli/dstest/configs/ratis.yml`
- Aptos Core: `/home/luanli/aptos`

### 快速命令参考

```bash
# 快速启动
cd /home/luanli/dstest/aptos && ./quickstart.sh all

# 仅生成配置（不运行）
python3 generate_aptos_config.py --output-dir configs

# 清理
./aptos_clean.sh configs

# 查看帮助
./quickstart.sh
python3 generate_aptos_config.py --help
```

---

**✅ 系统已准备完毕，可以开始测试 Aptos！**

**建议命令**:
```bash
cd /home/luanli/dstest/aptos
./quickstart.sh all
```

**预期时间**: 2-5 分钟（取决于节点启动时间）

**关键输出**: `/home/luanli/dstest/output/aptos-test_pct_0/`
