


set -e  # 如果任何命令失败则退出



# 检查 Go 是否已安装
if ! command -v go &> /dev/null; then
	echo "Go 未安装，正在安装..."
	mkdir -p ~/lib
	cd ~/lib
	wget -q https://go.dev/dl/go1.20.14.linux-amd64.tar.gz
	sudo tar -C /usr/local -xzf go1.20.14.linux-amd64.tar.gz
	echo "Go 1.20.14 安装完成"
else
	echo "Go 已安装："
	go version
fi



# 如果不存在 ratis/ 则clone
if [ ! -d "ratis" ]; then
    cd ..
	echo "克隆 Ratis 仓库..."
	git clone git@github.com:apache/ratis.git
	cd -
fi

# 安装 maven
if ! command -v mvn &> /dev/null; then
	echo "Maven 未安装，正在安装..."
	sudo apt update
	sudo apt install -y maven
else
	echo "Maven 已安装："
	mvn -version
fi