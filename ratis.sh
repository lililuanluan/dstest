#!/bin/bash


# 返回项目目录
cd "$(dirname "$0")"



# 检查是否需要构建 Ratis
# if [ ! -f "ratis/ratis-examples/target/ratis-examples-*-bin/ratis-examples-*/bin/server.sh" ]; then
# 	echo "构建 Ratis（首次需要较长时间，约 5-10 分钟）..."
# 	cd ratis
# 	mvn clean package -DskipTests -q
# 	cd ..
# 	echo "✓ Ratis 构建完成"
# fi

# 确保 Go 和 Maven 在 PATH 中
export PATH="/usr/local/go/bin:$HOME/lib/maven/bin:$PATH"

echo "下载 Go 模块..."
go mod download      

echo "修复依赖..."
go get -u github.com/daaku/go.zipexe

go mod verify

echo "构建 dstest..."
go build  cmd/dstest/main.go

echo "✓ 构建成功！"

# 创建输出目录
echo "创建输出目录..."
mkdir -p ./output

# 修复脚本权限
chmod +x ./scripts/*.sh

echo "运行 dstest..."
cd cmd/dstest/
./dstest run -c ../../configs/ratis.yml