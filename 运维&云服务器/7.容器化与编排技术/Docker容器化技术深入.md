# Docker容器化技术深入

> 话说这Docker啊，就像相声界的包袱铺，什么都能往里装，装完了还能到处搬。今天咱就聊聊怎么用Docker把应用打包得严严实实，让它在哪都能跑得欢。

## Docker企业级部署架构

### Docker Engine集群部署
企业环境的Docker可不能随便来，得有模有样：

```bash
#!/bin/bash
# Docker企业级安装部署脚本 - 专业版

# 环境准备与检查
prepare_docker_environment() {
    echo "准备Docker企业环境，就像搭建专业舞台"
    
    # 系统要求检查
    check_system_requirements() {
        echo "检查系统要求"
        
        # 检查内核版本
        kernel_version=$(uname -r | cut -d. -f1-2)
        required_version="3.10"
        
        if [ "$(printf '%s\n' "$required_version" "$kernel_version" | sort -V | head -n1)" != "$required_version" ]; then
            echo "错误：内核版本过低，需要 >= $required_version"
            return 1
        fi
        
        # 检查系统架构
        if [ "$(uname -m)" != "x86_64" ]; then
            echo "警告：非x86_64架构，可能存在兼容性问题"
        fi
        
        # 检查存储空间
        available_space=$(df -BG /var/lib | awk 'NR==2 {print $4}' | sed 's/G//')
        if [ "$available_space" -lt 20 ]; then
            echo "警告：/var/lib可用空间不足20GB"
        fi
        
        # 检查内存
        memory_gb=$(free -g | awk '/^Mem:/{print $2}')
        if [ "$memory_gb" -lt 2 ]; then
            echo "警告：内存不足2GB，可能影响容器性能"
        fi
        
        echo "系统要求检查完成"
    }
    
    # 卸载旧版本Docker
    remove_old_docker() {
        echo "清理旧版本Docker"
        
        if [ -f /etc/redhat-release ]; then
            yum remove -y docker \
                         docker-client \
                         docker-client-latest \
                         docker-common \
                         docker-latest \
                         docker-latest-logrotate \
                         docker-logrotate \
                         docker-engine
        else
            apt-get remove -y docker \
                             docker-engine \
                             docker.io \
                             containerd \
                             runc
        fi
        
        echo "旧版本清理完成"
    }
    
    # 配置存储驱动
    setup_storage_driver() {
        echo "配置存储驱动"
        
        # 创建Docker配置目录
        mkdir -p /etc/docker
        
        # 选择最佳存储驱动
        if lsblk -f | grep -q xfs; then
            storage_driver="overlay2"
        else
            storage_driver="overlay2"
        fi
        
        # Docker daemon配置
        cat > /etc/docker/daemon.json << EOF
{
    "storage-driver": "$storage_driver",
    "storage-opts": [
        "overlay2.override_kernel_check=true"
    ],
    "data-root": "/var/lib/docker",
    "exec-opts": ["native.cgroupdriver=systemd"],
    "log-driver": "json-file",
    "log-opts": {
        "max-size": "100m",
        "max-file": "3"
    },
    "live-restore": true,
    "userland-proxy": false,
    "default-ulimits": {
        "nofile": {
            "Name": "nofile",
            "Hard": 64000,
            "Soft": 64000
        }
    }
}
EOF
        
        echo "存储驱动配置完成: $storage_driver"
    }
    
    check_system_requirements
    remove_old_docker
    setup_storage_driver
}

# 安装Docker CE
install_docker_ce() {
    echo "安装Docker CE，就像请专业演员"
    
    local docker_version=${1:-"latest"}
    
    # 添加Docker官方仓库
    setup_docker_repository() {
        if [ -f /etc/redhat-release ]; then
            # CentOS/RHEL
            yum install -y yum-utils device-mapper-persistent-data lvm2
            yum-config-manager --add-repo https://download.docker.com/linux/centos/docker-ce.repo
            
            # 启用边缘和测试仓库（可选）
            # yum-config-manager --enable docker-ce-edge
            # yum-config-manager --enable docker-ce-test
        else
            # Ubuntu/Debian
            apt-get update
            apt-get install -y apt-transport-https ca-certificates curl gnupg lsb-release
            
            curl -fsSL https://download.docker.com/linux/ubuntu/gpg | gpg --dearmor -o /usr/share/keyrings/docker-archive-keyring.gpg
            
            echo "deb [arch=amd64 signed-by=/usr/share/keyrings/docker-archive-keyring.gpg] https://download.docker.com/linux/ubuntu $(lsb_release -cs) stable" | tee /etc/apt/sources.list.d/docker.list > /dev/null
            
            apt-get update
        fi
    }
    
    # 安装Docker软件包
    install_docker_packages() {
        if [ -f /etc/redhat-release ]; then
            if [ "$docker_version" = "latest" ]; then
                yum install -y docker-ce docker-ce-cli containerd.io docker-compose-plugin
            else
                # 安装特定版本
                yum list docker-ce --showduplicates | sort -r
                yum install -y docker-ce-$docker_version docker-ce-cli-$docker_version containerd.io docker-compose-plugin
            fi
        else
            if [ "$docker_version" = "latest" ]; then
                apt-get install -y docker-ce docker-ce-cli containerd.io docker-compose-plugin
            else
                # 安装特定版本
                apt-cache madison docker-ce
                apt-get install -y docker-ce=$docker_version docker-ce-cli=$docker_version containerd.io docker-compose-plugin
            fi
        fi
    }
    
    # 配置Docker服务
    configure_docker_service() {
        echo "配置Docker服务"
        
        # 创建systemd目录
        mkdir -p /etc/systemd/system/docker.service.d
        
        # 自定义service配置
        cat > /etc/systemd/system/docker.service.d/override.conf << 'EOF'
[Service]
ExecStart=
ExecStart=/usr/bin/dockerd
LimitNOFILE=1048576
LimitNPROC=1048576
LimitCORE=infinity
TasksMax=infinity
TimeoutStartSec=0
Delegate=yes
KillMode=process
Restart=on-failure
StartLimitBurst=3
StartLimitInterval=60s
EOF

        # 重载systemd配置
        systemctl daemon-reload
        
        # 启用并启动Docker
        systemctl enable docker
        systemctl start docker
        
        # 验证安装
        docker --version
        docker info
        
        echo "Docker服务配置完成"
    }
    
    # 配置用户组
    setup_docker_group() {
        echo "配置Docker用户组"
        
        # 创建docker组
        groupadd docker 2>/dev/null || true
        
        # 添加当前用户到docker组
        if [ -n "$SUDO_USER" ]; then
            usermod -aG docker $SUDO_USER
            echo "用户 $SUDO_USER 已添加到docker组"
        fi
        
        echo "Docker用户组配置完成"
    }
    
    setup_docker_repository
    install_docker_packages
    configure_docker_service
    setup_docker_group
    
    echo "Docker CE安装完成，版本: $docker_version"
}

# 配置Docker网络
configure_docker_networking() {
    echo "配置Docker网络，网络是生命线"
    
    # 创建自定义网络
    create_custom_networks() {
        echo "创建自定义网络"
        
        # 前端网络
        docker network create \
            --driver bridge \
            --subnet=172.18.0.0/16 \
            --gateway=172.18.0.1 \
            frontend
        
        # 后端网络
        docker network create \
            --driver bridge \
            --subnet=172.19.0.0/16 \
            --gateway=172.19.0.1 \
            backend
        
        # 数据库网络
        docker network create \
            --driver bridge \
            --subnet=172.20.0.0/16 \
            --gateway=172.20.0.1 \
            database
        
        # 监控网络
        docker network create \
            --driver bridge \
            --subnet=172.21.0.0/16 \
            --gateway=172.21.0.1 \
            monitoring
        
        echo "自定义网络创建完成"
    }
    
    # 配置网络策略
    configure_network_policies() {
        echo "配置网络策略"
        
        # 配置iptables规则
        cat > /etc/docker/iptables-rules.sh << 'EOF'
#!/bin/bash
# Docker网络安全规则

# 清理现有规则
iptables -F DOCKER-USER 2>/dev/null || true

# 允许established连接
iptables -I DOCKER-USER -m conntrack --ctstate RELATED,ESTABLISHED -j ACCEPT

# 允许内部网络通信
iptables -I DOCKER-USER -s 172.18.0.0/16 -d 172.19.0.0/16 -j ACCEPT
iptables -I DOCKER-USER -s 172.19.0.0/16 -d 172.20.0.0/16 -j ACCEPT

# 拒绝其他跨网络通信
iptables -I DOCKER-USER -s 172.18.0.0/16 -d 172.20.0.0/16 -j DROP

# 允许监控网络访问所有网络
iptables -I DOCKER-USER -s 172.21.0.0/16 -j ACCEPT

# 记录被拒绝的连接
iptables -I DOCKER-USER -j LOG --log-prefix "DOCKER-USER-DENIED: "

# 默认拒绝
iptables -A DOCKER-USER -j DROP
EOF

        chmod +x /etc/docker/iptables-rules.sh
        
        # 在Docker启动后应用规则
        cat > /etc/systemd/system/docker-iptables.service << 'EOF'
[Unit]
Description=Docker iptables rules
After=docker.service
Requires=docker.service

[Service]
Type=oneshot
ExecStart=/etc/docker/iptables-rules.sh
RemainAfterExit=true

[Install]
WantedBy=multi-user.target
EOF

        systemctl enable docker-iptables.service
        
        echo "网络策略配置完成"
    }
    
    create_custom_networks
    configure_network_policies
}

# 配置Docker存储
configure_docker_storage() {
    echo "配置Docker存储，存储是根本"
    
    # 配置日志轮转
    setup_log_rotation() {
        echo "配置日志轮转"
        
        cat > /etc/logrotate.d/docker << 'EOF'
/var/lib/docker/containers/*/*.log {
    daily
    missingok
    rotate 7
    compress
    notifempty
    create 644 root root
    postrotate
        /bin/kill -USR1 $(cat /var/run/docker.pid 2>/dev/null) 2>/dev/null || true
    endscript
}
EOF
        
        echo "日志轮转配置完成"
    }
    
    # 配置存储清理
    setup_storage_cleanup() {
        echo "配置存储清理"
        
        cat > /etc/cron.daily/docker-cleanup << 'EOF'
#!/bin/bash
# Docker存储清理脚本

# 清理未使用的镜像
docker image prune -af --filter "until=72h"

# 清理未使用的容器
docker container prune -f --filter "until=24h"

# 清理未使用的网络
docker network prune -f

# 清理未使用的卷
docker volume prune -f

# 清理构建缓存
docker builder prune -af --filter "until=72h"

# 记录清理结果
echo "$(date): Docker cleanup completed" >> /var/log/docker-cleanup.log
EOF

        chmod +x /etc/cron.daily/docker-cleanup
        
        echo "存储清理配置完成"
    }
    
    # 配置存储监控
    setup_storage_monitoring() {
        echo "配置存储监控"
        
        cat > /usr/local/bin/docker-storage-monitor.sh << 'EOF'
#!/bin/bash
# Docker存储监控脚本

THRESHOLD=80
DOCKER_ROOT="/var/lib/docker"

# 检查存储使用率
usage=$(df -h "$DOCKER_ROOT" | awk 'NR==2 {print $5}' | sed 's/%//')

if [ "$usage" -gt "$THRESHOLD" ]; then
    echo "警告：Docker存储使用率已达到 ${usage}%"
    
    # 发送告警
    logger "Docker storage usage is at ${usage}%"
    
    # 可以添加邮件或其他告警方式
    # echo "Docker storage usage: ${usage}%" | mail -s "Docker Storage Alert" admin@company.com
fi

# 输出详细信息
docker system df
EOF

        chmod +x /usr/local/bin/docker-storage-monitor.sh
        
        # 添加到cron
        cat > /etc/cron.d/docker-storage-monitor << 'EOF'
# Docker存储监控
*/15 * * * * root /usr/local/bin/docker-storage-monitor.sh
EOF
        
        echo "存储监控配置完成"
    }
    
    setup_log_rotation
    setup_storage_cleanup
    setup_storage_monitoring
}

# 安装Docker Compose
install_docker_compose() {
    echo "安装Docker Compose，编排是艺术"
    
    local compose_version=${1:-"latest"}
    
    # 获取最新版本号
    if [ "$compose_version" = "latest" ]; then
        compose_version=$(curl -s https://api.github.com/repos/docker/compose/releases/latest | grep '"tag_name"' | cut -d'"' -f4)
    fi
    
    # 下载Docker Compose
    curl -L "https://github.com/docker/compose/releases/download/$compose_version/docker-compose-$(uname -s)-$(uname -m)" -o /usr/local/bin/docker-compose
    
    # 设置执行权限
    chmod +x /usr/local/bin/docker-compose
    
    # 创建符号链接
    ln -sf /usr/local/bin/docker-compose /usr/bin/docker-compose
    
    # 验证安装
    docker-compose --version
    
    echo "Docker Compose安装完成，版本: $compose_version"
}

# 配置Docker安全
configure_docker_security() {
    echo "配置Docker安全，安全是底线"
    
    # 配置TLS
    setup_docker_tls() {
        echo "配置Docker TLS"
        
        # 创建证书目录
        mkdir -p /etc/docker/certs
        cd /etc/docker/certs
        
        # 生成CA私钥
        openssl genrsa -out ca-key.pem 4096
        
        # 生成CA证书
        openssl req -new -x509 -days 365 -key ca-key.pem -sha256 -out ca.pem -subj "/C=CN/ST=Beijing/L=Beijing/O=Company/CN=docker-ca"
        
        # 生成服务器私钥
        openssl genrsa -out server-key.pem 4096
        
        # 生成服务器证书请求
        openssl req -subj "/C=CN/ST=Beijing/L=Beijing/O=Company/CN=docker-server" -sha256 -new -key server-key.pem -out server.csr
        
        # 配置服务器证书扩展
        cat > server-extfile.cnf << 'EOF'
subjectAltName = DNS:docker-server,IP:127.0.0.1,IP:$(hostname -I | awk '{print $1}')
extendedKeyUsage = serverAuth
EOF
        
        # 生成服务器证书
        openssl x509 -req -days 365 -sha256 -in server.csr -CA ca.pem -CAkey ca-key.pem -out server-cert.pem -extfile server-extfile.cnf -CAcreateserial
        
        # 生成客户端私钥
        openssl genrsa -out client-key.pem 4096
        
        # 生成客户端证书请求
        openssl req -subj "/C=CN/ST=Beijing/L=Beijing/O=Company/CN=docker-client" -new -key client-key.pem -out client.csr
        
        # 配置客户端证书扩展
        cat > client-extfile.cnf << 'EOF'
extendedKeyUsage = clientAuth
EOF
        
        # 生成客户端证书
        openssl x509 -req -days 365 -sha256 -in client.csr -CA ca.pem -CAkey ca-key.pem -out client-cert.pem -extfile client-extfile.cnf -CAcreateserial
        
        # 设置权限
        chmod 600 ca-key.pem server-key.pem client-key.pem
        chmod 644 ca.pem server-cert.pem client-cert.pem
        
        # 清理临时文件
        rm -f server.csr client.csr server-extfile.cnf client-extfile.cnf
        
        echo "Docker TLS配置完成"
    }
    
    # 配置用户命名空间
    setup_user_namespace() {
        echo "配置用户命名空间"
        
        # 创建dockremap用户
        useradd -r -s /bin/false dockremap 2>/dev/null || true
        
        # 配置子UID和子GID
        echo "dockremap:231072:65536" >> /etc/subuid
        echo "dockremap:231072:65536" >> /etc/subgid
        
        # 更新daemon.json
        python3 << 'EOF'
import json

config_file = "/etc/docker/daemon.json"
try:
    with open(config_file, 'r') as f:
        config = json.load(f)
except FileNotFoundError:
    config = {}

config["userns-remap"] = "dockremap"

with open(config_file, 'w') as f:
    json.dump(config, f, indent=4)
EOF
        
        echo "用户命名空间配置完成"
    }
    
    # 配置安全选项
    configure_security_options() {
        echo "配置安全选项"
        
        # 更新daemon.json
        python3 << 'EOF'
import json

config_file = "/etc/docker/daemon.json"
try:
    with open(config_file, 'r') as f:
        config = json.load(f)
except FileNotFoundError:
    config = {}

config.update({
    "icc": False,
    "userland-proxy": False,
    "no-new-privileges": True,
    "seccomp-profile": "/etc/docker/seccomp.json",
    "selinux-enabled": False
})

with open(config_file, 'w') as f:
    json.dump(config, f, indent=4)
EOF
        
        # 下载默认seccomp配置
        curl -o /etc/docker/seccomp.json https://raw.githubusercontent.com/moby/moby/master/profiles/seccomp/default.json
        
        echo "安全选项配置完成"
    }
    
    setup_docker_tls
    setup_user_namespace
    configure_security_options
}

# 主函数
main() {
    echo "开始部署Docker企业级环境"
    
    case "$1" in
        "prepare")
            prepare_docker_environment
            ;;
        "install")
            install_docker_ce "$2"
            ;;
        "network")
            configure_docker_networking
            ;;
        "storage")
            configure_docker_storage
            ;;
        "compose")
            install_docker_compose "$2"
            ;;
        "security")
            configure_docker_security
            ;;
        "full")
            prepare_docker_environment
            install_docker_ce "latest"
            configure_docker_networking
            configure_docker_storage
            install_docker_compose "latest"
            configure_docker_security
            ;;
        *)
            echo "用法: $0 {prepare|install|network|storage|compose|security|full} [参数]"
            echo "prepare: 准备环境"
            echo "install [version]: 安装Docker CE"
            echo "network: 配置Docker网络"
            echo "storage: 配置Docker存储"
            echo "compose [version]: 安装Docker Compose"
            echo "security: 配置Docker安全"
            echo "full: 完整安装配置"
            ;;
    esac
}

main "$@"
```

## 容器镜像制作与优化

### 多阶段构建最佳实践

```dockerfile
# 生产级Dockerfile示例 - 就像精心编排的相声
# Node.js应用多阶段构建

# 阶段1：构建环境
FROM node:16-alpine AS builder

# 设置工作目录
WORKDIR /app

# 复制package文件
COPY package*.json ./

# 安装依赖（包含开发依赖）
RUN npm ci --only=production && npm cache clean --force

# 复制源代码
COPY . .

# 构建应用
RUN npm run build

# 阶段2：运行环境
FROM node:16-alpine AS runner

# 创建非root用户
RUN addgroup --system --gid 1001 nodejs && \
    adduser --system --uid 1001 nextjs

# 设置工作目录
WORKDIR /app

# 从构建阶段复制文件
COPY --from=builder --chown=nextjs:nodejs /app/dist ./dist
COPY --from=builder --chown=nextjs:nodejs /app/node_modules ./node_modules
COPY --from=builder --chown=nextjs:nodejs /app/package.json ./package.json

# 切换到非root用户
USER nextjs

# 暴露端口
EXPOSE 3000

# 健康检查
HEALTHCHECK --interval=30s --timeout=3s --start-period=5s --retries=3 \
    CMD curl -f http://localhost:3000/health || exit 1

# 启动应用
CMD ["npm", "start"]
```

### 镜像构建优化脚本

```bash
#!/bin/bash
# Docker镜像构建优化脚本 - 追求完美的那种

build_optimized_image() {
    echo "构建优化镜像，每个字节都要精打细算"
    
    local image_name=$1
    local dockerfile_path=${2:-"Dockerfile"}
    local build_context=${3:-"."}
    
    if [ -z "$image_name" ]; then
        echo "请提供镜像名称"
        exit 1
    fi
    
    # 构建参数
    local build_args=""
    local cache_from=""
    local target=""
    
    # 多阶段构建优化
    optimize_multistage_build() {
        echo "优化多阶段构建"
        
        # 检查是否为多阶段构建
        if grep -q "FROM.*AS" "$dockerfile_path"; then
            echo "检测到多阶段构建，启用缓存优化"
            
            # 构建并缓存中间阶段
            local stages=$(grep "FROM.*AS" "$dockerfile_path" | awk '{print $NF}')
            
            for stage in $stages; do
                echo "构建中间阶段: $stage"
                docker build \
                    --target "$stage" \
                    --cache-from "$image_name:$stage" \
                    -t "$image_name:$stage" \
                    -f "$dockerfile_path" \
                    "$build_context"
                
                cache_from="$cache_from --cache-from $image_name:$stage"
            done
        fi
    }
    
    # BuildKit优化
    enable_buildkit_optimization() {
        echo "启用BuildKit优化"
        
        export DOCKER_BUILDKIT=1
        export BUILDKIT_PROGRESS=plain
        
        # 检查是否有.dockerignore
        if [ ! -f ".dockerignore" ]; then
            echo "创建默认.dockerignore"
            cat > .dockerignore << 'EOF'
# Git
.git
.gitignore
README.md

# Docker
Dockerfile*
docker-compose*.yml
.dockerignore

# 依赖和缓存
node_modules
npm-debug.log*
.npm
.node_repl_history

# 日志
*.log
logs

# 临时文件
.tmp
.temp
*.tmp
*.temp

# IDE
.vscode
.idea
*.swp
*.swo

# OS
.DS_Store
Thumbs.db

# 测试
coverage
.nyc_output
test
tests
spec
specs
__tests__

# 文档
docs
documentation
*.md
EOF
        fi
    }
    
    # 安全扫描
    security_scan() {
        echo "执行安全扫描"
        
        # 使用Trivy扫描
        if command -v trivy >/dev/null 2>&1; then
            echo "使用Trivy进行漏洞扫描"
            trivy image --exit-code 0 --severity HIGH,CRITICAL "$image_name:latest"
        fi
        
        # 使用Docker scan（如果可用）
        if docker scan --help >/dev/null 2>&1; then
            echo "使用Docker scan进行扫描"
            docker scan "$image_name:latest" || true
        fi
    }
    
    # 镜像分析
    analyze_image() {
        echo "分析镜像大小和层次"
        
        # 显示镜像信息
        docker images "$image_name:latest" --format "table {{.Repository}}\t{{.Tag}}\t{{.Size}}\t{{.CreatedAt}}"
        
        # 显示镜像历史
        echo "镜像构建历史："
        docker history "$image_name:latest" --no-trunc
        
        # 使用dive分析（如果可用）
        if command -v dive >/dev/null 2>&1; then
            echo "使用dive分析镜像层次"
            dive "$image_name:latest"
        fi
    }
    
    # 执行优化构建
    echo "开始优化构建过程"
    
    enable_buildkit_optimization
    optimize_multistage_build
    
    # 主构建命令
    echo "执行主构建"
    docker build \
        --build-arg BUILDKIT_INLINE_CACHE=1 \
        $cache_from \
        --compress \
        --no-cache=false \
        -t "$image_name:latest" \
        -t "$image_name:$(date +%Y%m%d-%H%M%S)" \
        -f "$dockerfile_path" \
        "$build_context"
    
    # 构建后优化
    echo "执行构建后优化"
    
    # 压缩镜像
    docker image prune -f
    
    # 安全扫描
    security_scan
    
    # 分析镜像
    analyze_image
    
    echo "镜像构建优化完成"
}

# 镜像清理和维护
maintain_images() {
    echo "镜像维护，定期大扫除"
    
    # 清理悬空镜像
    cleanup_dangling_images() {
        echo "清理悬空镜像"
        
        dangling_images=$(docker images -f "dangling=true" -q)
        if [ -n "$dangling_images" ]; then
            docker rmi $dangling_images
            echo "已清理悬空镜像"
        else
            echo "没有悬空镜像需要清理"
        fi
    }
    
    # 清理未使用的镜像
    cleanup_unused_images() {
        echo "清理未使用的镜像"
        
        # 清理7天前的镜像
        docker image prune -af --filter "until=168h"
        
        echo "已清理未使用的镜像"
    }
    
    # 镜像大小优化建议
    suggest_optimizations() {
        echo "镜像优化建议"
        
        # 分析大镜像
        echo "最大的镜像："
        docker images --format "table {{.Repository}}\t{{.Tag}}\t{{.Size}}" | sort -k3 -hr | head -10
        
        # 优化建议
        cat << 'EOF'

镜像优化建议：
1. 使用Alpine Linux基础镜像
2. 多阶段构建减少最终镜像大小
3. 合并RUN指令减少层数
4. 清理包管理器缓存
5. 使用.dockerignore排除不必要文件
6. 选择合适的基础镜像版本
7. 避免安装不必要的包

EOF
    }
    
    cleanup_dangling_images
    cleanup_unused_images
    suggest_optimizations
}

# 镜像安全加固
secure_images() {
    echo "镜像安全加固，安全第一"
    
    # 扫描镜像漏洞
    scan_vulnerabilities() {
        local image_name=$1
        
        echo "扫描镜像漏洞: $image_name"
        
        # 安装并使用Trivy
        if ! command -v trivy >/dev/null 2>&1; then
            echo "安装Trivy漏洞扫描器"
            
            if [ -f /etc/redhat-release ]; then
                # CentOS/RHEL
                rpm -ivh https://github.com/aquasecurity/trivy/releases/download/v0.34.0/trivy_0.34.0_Linux-64bit.rpm
            else
                # Ubuntu/Debian
                wget https://github.com/aquasecurity/trivy/releases/download/v0.34.0/trivy_0.34.0_Linux-64bit.deb
                dpkg -i trivy_0.34.0_Linux-64bit.deb
            fi
        fi
        
        # 执行扫描
        trivy image --format table --exit-code 1 --severity HIGH,CRITICAL "$image_name"
        
        # 生成详细报告
        trivy image --format json --output "/tmp/trivy-report-$(date +%Y%m%d).json" "$image_name"
        
        echo "漏洞扫描完成，报告保存在 /tmp/trivy-report-$(date +%Y%m%d).json"
    }
    
    # 内容信任签名
    enable_content_trust() {
        echo "启用内容信任签名"
        
        # 设置环境变量
        export DOCKER_CONTENT_TRUST=1
        export DOCKER_CONTENT_TRUST_SERVER=https://notary.company.com
        
        echo "内容信任已启用"
        echo "推送镜像时将自动签名"
    }
    
    # 运行时安全配置
    runtime_security_config() {
        echo "运行时安全配置建议"
        
        cat << 'EOF'
运行时安全最佳实践：

1. 使用非root用户运行容器
   docker run --user 1000:1000 image_name

2. 只读根文件系统
   docker run --read-only image_name

3. 禁用特权模式
   避免使用 --privileged

4. 限制capabilities
   docker run --cap-drop=ALL --cap-add=NET_BIND_SERVICE image_name

5. 使用seccomp配置
   docker run --security-opt seccomp=seccomp.json image_name

6. 网络隔离
   docker run --network=none image_name

7. 资源限制
   docker run --memory=512m --cpus="1.0" image_name

EOF
    }
    
    if [ -n "$1" ]; then
        scan_vulnerabilities "$1"
    fi
    
    enable_content_trust
    runtime_security_config
}

# 主函数
main() {
    case "$1" in
        "build")
            build_optimized_image "$2" "$3" "$4"
            ;;
        "maintain")
            maintain_images
            ;;
        "secure")
            secure_images "$2"
            ;;
        *)
            echo "用法: $0 {build|maintain|secure} [参数]"
            echo "build <image_name> [dockerfile] [context]: 构建优化镜像"
            echo "maintain: 镜像维护"
            echo "secure [image_name]: 镜像安全检查"
            ;;
    esac
}

main "$@"
```

## Docker Compose企业级编排

### 完整的微服务架构示例

```yaml
# docker-compose.yml - 企业级微服务编排
version: '3.8'

# 网络定义
networks:
  frontend:
    driver: bridge
    ipam:
      config:
        - subnet: 172.18.0.0/16
  backend:
    driver: bridge
    ipam:
      config:
        - subnet: 172.19.0.0/16
  database:
    driver: bridge
    internal: true
    ipam:
      config:
        - subnet: 172.20.0.0/16
  monitoring:
    driver: bridge
    ipam:
      config:
        - subnet: 172.21.0.0/16

# 卷定义
volumes:
  mysql_data:
    driver: local
  redis_data:
    driver: local
  prometheus_data:
    driver: local
  grafana_data:
    driver: local
  nginx_logs:
    driver: local

# 服务定义
services:
  # 反向代理和负载均衡
  nginx:
    image: nginx:1.21-alpine
    container_name: nginx-proxy
    restart: unless-stopped
    ports:
      - "80:80"
      - "443:443"
    volumes:
      - ./nginx/nginx.conf:/etc/nginx/nginx.conf:ro
      - ./nginx/conf.d:/etc/nginx/conf.d:ro
      - ./ssl:/etc/nginx/ssl:ro
      - nginx_logs:/var/log/nginx
    networks:
      - frontend
      - backend
    depends_on:
      - web-app
      - api-gateway
    healthcheck:
      test: ["CMD", "curl", "-f", "http://localhost/health"]
      interval: 30s
      timeout: 10s
      retries: 3
      start_period: 30s
    logging:
      driver: "json-file"
      options:
        max-size: "100m"
        max-file: "3"

  # Web应用
  web-app:
    build:
      context: ./frontend
      dockerfile: Dockerfile
      args:
        - NODE_ENV=production
    container_name: web-app
    restart: unless-stopped
    expose:
      - "3000"
    environment:
      - NODE_ENV=production
      - API_URL=http://api-gateway:8080
    networks:
      - frontend
    volumes:
      - ./frontend/public:/app/public:ro
    healthcheck:
      test: ["CMD", "curl", "-f", "http://localhost:3000/health"]
      interval: 30s
      timeout: 10s
      retries: 3
    deploy:
      replicas: 2
      resources:
        limits:
          cpus: '1.0'
          memory: 512M
        reservations:
          cpus: '0.5'
          memory: 256M

  # API网关
  api-gateway:
    build:
      context: ./api-gateway
      dockerfile: Dockerfile
    container_name: api-gateway
    restart: unless-stopped
    expose:
      - "8080"
    environment:
      - NODE_ENV=production
      - REDIS_URL=redis://redis:6379
      - USER_SERVICE_URL=http://user-service:3001
      - ORDER_SERVICE_URL=http://order-service:3002
    networks:
      - frontend
      - backend
    depends_on:
      - redis
      - user-service
      - order-service
    healthcheck:
      test: ["CMD", "curl", "-f", "http://localhost:8080/health"]
      interval: 30s
      timeout: 10s
      retries: 3
    deploy:
      resources:
        limits:
          cpus: '1.0'
          memory: 512M

  # 用户服务
  user-service:
    build:
      context: ./services/user-service
      dockerfile: Dockerfile
    container_name: user-service
    restart: unless-stopped
    expose:
      - "3001"
    environment:
      - NODE_ENV=production
      - DB_HOST=mysql
      - DB_USER=app_user
      - DB_PASSWORD_FILE=/run/secrets/db_password
      - DB_NAME=user_db
      - REDIS_URL=redis://redis:6379
    networks:
      - backend
      - database
    depends_on:
      - mysql
      - redis
    secrets:
      - db_password
    healthcheck:
      test: ["CMD", "curl", "-f", "http://localhost:3001/health"]
      interval: 30s
      timeout: 10s
      retries: 3
    deploy:
      replicas: 2
      resources:
        limits:
          cpus: '0.5'
          memory: 256M

  # 订单服务
  order-service:
    build:
      context: ./services/order-service
      dockerfile: Dockerfile
    container_name: order-service
    restart: unless-stopped
    expose:
      - "3002"
    environment:
      - NODE_ENV=production
      - DB_HOST=mysql
      - DB_USER=app_user
      - DB_PASSWORD_FILE=/run/secrets/db_password
      - DB_NAME=order_db
      - REDIS_URL=redis://redis:6379
    networks:
      - backend
      - database
    depends_on:
      - mysql
      - redis
    secrets:
      - db_password
    healthcheck:
      test: ["CMD", "curl", "-f", "http://localhost:3002/health"]
      interval: 30s
      timeout: 10s
      retries: 3
    deploy:
      replicas: 2
      resources:
        limits:
          cpus: '0.5'
          memory: 256M

  # MySQL数据库
  mysql:
    image: mysql:8.0
    container_name: mysql-db
    restart: unless-stopped
    environment:
      - MYSQL_ROOT_PASSWORD_FILE=/run/secrets/mysql_root_password
      - MYSQL_USER=app_user
      - MYSQL_PASSWORD_FILE=/run/secrets/db_password
    networks:
      - database
    volumes:
      - mysql_data:/var/lib/mysql
      - ./mysql/init:/docker-entrypoint-initdb.d:ro
      - ./mysql/conf.d:/etc/mysql/conf.d:ro
    secrets:
      - mysql_root_password
      - db_password
    healthcheck:
      test: ["CMD", "mysqladmin", "ping", "-h", "localhost"]
      interval: 30s
      timeout: 10s
      retries: 3
      start_period: 30s
    deploy:
      resources:
        limits:
          cpus: '2.0'
          memory: 2G
        reservations:
          cpus: '1.0'
          memory: 1G

  # Redis缓存
  redis:
    image: redis:7-alpine
    container_name: redis-cache
    restart: unless-stopped
    command: >
      redis-server
      --requirepass ${REDIS_PASSWORD}
      --appendonly yes
      --appendfsync everysec
      --maxmemory 512mb
      --maxmemory-policy allkeys-lru
    networks:
      - backend
    volumes:
      - redis_data:/data
      - ./redis/redis.conf:/usr/local/etc/redis/redis.conf:ro
    healthcheck:
      test: ["CMD", "redis-cli", "ping"]
      interval: 30s
      timeout: 10s
      retries: 3
    deploy:
      resources:
        limits:
          cpus: '0.5'
          memory: 512M

  # Prometheus监控
  prometheus:
    image: prom/prometheus:latest
    container_name: prometheus
    restart: unless-stopped
    ports:
      - "9090:9090"
    command:
      - '--config.file=/etc/prometheus/prometheus.yml'
      - '--storage.tsdb.path=/prometheus'
      - '--web.console.libraries=/etc/prometheus/console_libraries'
      - '--web.console.templates=/etc/prometheus/consoles'
      - '--storage.tsdb.retention.time=200h'
      - '--web.enable-lifecycle'
    networks:
      - monitoring
      - backend
    volumes:
      - ./prometheus:/etc/prometheus:ro
      - prometheus_data:/prometheus
    healthcheck:
      test: ["CMD", "wget", "--quiet", "--tries=1", "--spider", "http://localhost:9090/-/healthy"]
      interval: 30s
      timeout: 10s
      retries: 3

  # Grafana仪表板
  grafana:
    image: grafana/grafana:latest
    container_name: grafana
    restart: unless-stopped
    ports:
      - "3000:3000"
    environment:
      - GF_SECURITY_ADMIN_PASSWORD=admin123
      - GF_INSTALL_PLUGINS=grafana-piechart-panel
    networks:
      - monitoring
    volumes:
      - grafana_data:/var/lib/grafana
      - ./grafana/dashboards:/etc/grafana/provisioning/dashboards:ro
      - ./grafana/datasources:/etc/grafana/provisioning/datasources:ro
    depends_on:
      - prometheus
    healthcheck:
      test: ["CMD", "curl", "-f", "http://localhost:3000/api/health"]
      interval: 30s
      timeout: 10s
      retries: 3

  # 日志收集
  fluentd:
    build:
      context: ./fluentd
      dockerfile: Dockerfile
    container_name: fluentd
    restart: unless-stopped
    ports:
      - "24224:24224"
    networks:
      - monitoring
    volumes:
      - ./fluentd/conf:/fluentd/etc:ro
      - /var/log:/var/log:ro
    environment:
      - FLUENTD_CONF=fluent.conf

# 密钥定义
secrets:
  mysql_root_password:
    external: true
  db_password:
    external: true

# 配置定义
configs:
  nginx_config:
    external: true
  prometheus_config:
    external: true
```

---

> 这Docker就像相声界的万能道具，什么都能装，装完了还能到处演出。掌握了Docker，您就是容器界的魔术师，让应用在任何地方都能如鱼得水！
