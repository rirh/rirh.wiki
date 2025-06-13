# Web服务器配置与调优

## 开门见山

Web服务器这活儿，就像饭店的前台，来一桌客人得招呼好，来一万桌客人也不能乱套。今天咱们聊聊Nginx、Apache这些"店小二"的手艺，从基础配置到性能调优，从单机扛压到集群负载，样样都得拿得出手。

## Nginx高性能配置

### 核心架构优化
```bash
#!/bin/bash
# Nginx高性能配置脚本

# 系统参数调优
optimize_system_for_nginx() {
    echo "=== 系统参数优化 ==="
    
    # 内核参数调优
    cat >> /etc/sysctl.conf << 'EOF'
# Nginx网络优化
net.core.rmem_max = 134217728
net.core.wmem_max = 134217728
net.ipv4.tcp_rmem = 4096 87380 134217728
net.ipv4.tcp_wmem = 4096 65536 134217728
net.core.netdev_max_backlog = 5000
net.core.somaxconn = 65535

# 文件描述符
fs.file-max = 2097152
fs.nr_open = 2097152

# TCP优化
net.ipv4.tcp_keepalive_time = 600
net.ipv4.tcp_keepalive_intvl = 30
net.ipv4.tcp_keepalive_probes = 3
net.ipv4.tcp_fin_timeout = 30
net.ipv4.tcp_tw_reuse = 1
net.ipv4.tcp_max_syn_backlog = 8192
net.ipv4.tcp_max_tw_buckets = 5000

# 内存管理
vm.swappiness = 10
vm.overcommit_memory = 1
EOF

    sysctl -p
    
    # 限制调整
    cat > /etc/security/limits.d/nginx.conf << 'EOF'
nginx soft nofile 1048576
nginx hard nofile 1048576
nginx soft nproc 1048576
nginx hard nproc 1048576
* soft nofile 1048576
* hard nofile 1048576
EOF

    echo "系统参数优化完成"
}

# Nginx主配置优化
create_optimized_nginx_conf() {
    cat > /etc/nginx/nginx.conf << 'EOF'
# Nginx高性能配置
user nginx;
worker_processes auto;
worker_cpu_affinity auto;
worker_rlimit_nofile 1048576;

# 错误日志
error_log /var/log/nginx/error.log warn;
pid /var/run/nginx.pid;

events {
    # 事件模型
    use epoll;
    worker_connections 65535;
    multi_accept on;
    accept_mutex off;
    
    # 工作进程优化
    worker_aio_requests 32;
}

http {
    # 基础设置
    include /etc/nginx/mime.types;
    default_type application/octet-stream;
    
    # 字符集
    charset utf-8;
    
    # 日志格式
    log_format main '$remote_addr - $remote_user [$time_local] "$request" '
                   '$status $body_bytes_sent "$http_referer" '
                   '"$http_user_agent" "$http_x_forwarded_for" '
                   '$request_time $upstream_response_time';
    
    # 访问日志
    access_log /var/log/nginx/access.log main buffer=64k flush=5s;
    
    # 性能优化
    sendfile on;
    tcp_nopush on;
    tcp_nodelay on;
    
    # 连接超时
    keepalive_timeout 65;
    keepalive_requests 10000;
    client_header_timeout 60;
    client_body_timeout 60;
    send_timeout 60;
    
    # 缓冲区大小
    client_header_buffer_size 4k;
    large_client_header_buffers 8 8k;
    client_max_body_size 50m;
    client_body_buffer_size 128k;
    
    # 代理缓冲
    proxy_connect_timeout 60;
    proxy_send_timeout 60;
    proxy_read_timeout 60;
    proxy_buffer_size 16k;
    proxy_buffers 32 16k;
    proxy_busy_buffers_size 64k;
    proxy_temp_file_write_size 64k;
    
    # 压缩配置
    gzip on;
    gzip_vary on;
    gzip_min_length 1k;
    gzip_comp_level 6;
    gzip_types
        text/plain
        text/css
        text/xml
        text/javascript
        application/json
        application/javascript
        application/xml+rss
        application/atom+xml
        image/svg+xml;
    
    # Brotli压缩（如果支持）
    brotli on;
    brotli_comp_level 6;
    brotli_types
        text/plain
        text/css
        application/json
        application/javascript
        text/xml
        application/xml
        application/xml+rss
        text/javascript;
    
    # 安全头
    add_header X-Frame-Options DENY always;
    add_header X-Content-Type-Options nosniff always;
    add_header X-XSS-Protection "1; mode=block" always;
    add_header Strict-Transport-Security "max-age=31536000; includeSubDomains" always;
    
    # 限流配置
    limit_req_zone $binary_remote_addr zone=api:10m rate=100r/s;
    limit_req_zone $binary_remote_addr zone=login:10m rate=5r/s;
    limit_conn_zone $binary_remote_addr zone=conn:10m;
    
    # 缓存配置
    proxy_cache_path /var/cache/nginx/proxy 
                     levels=1:2 
                     keys_zone=proxy_cache:50m 
                     inactive=60m 
                     max_size=1g;
    
    fastcgi_cache_path /var/cache/nginx/fastcgi 
                       levels=1:2 
                       keys_zone=fastcgi_cache:50m 
                       inactive=60m 
                       max_size=1g;
    
    # 上游服务器配置
    upstream backend {
        least_conn;
        server 192.168.1.10:8080 weight=3 max_fails=3 fail_timeout=30s;
        server 192.168.1.11:8080 weight=3 max_fails=3 fail_timeout=30s;
        server 192.168.1.12:8080 weight=2 max_fails=3 fail_timeout=30s backup;
        
        # 连接池
        keepalive 32;
        keepalive_requests 1000;
        keepalive_timeout 60s;
    }
    
    # 包含站点配置
    include /etc/nginx/conf.d/*.conf;
    include /etc/nginx/sites-enabled/*;
}
EOF

    echo "Nginx主配置创建完成"
}

# 站点配置模板
create_site_template() {
    local domain=$1
    local backend_port=${2:-8080}
    
    cat > "/etc/nginx/sites-available/$domain" << EOF
# $domain 站点配置
server {
    listen 80;
    listen [::]:80;
    server_name $domain www.$domain;
    
    # HTTP重定向到HTTPS
    return 301 https://\$server_name\$request_uri;
}

server {
    listen 443 ssl http2;
    listen [::]:443 ssl http2;
    server_name $domain www.$domain;
    
    # SSL配置
    ssl_certificate /etc/ssl/certs/$domain.crt;
    ssl_certificate_key /etc/ssl/private/$domain.key;
    ssl_session_cache shared:SSL:50m;
    ssl_session_timeout 1d;
    ssl_session_tickets off;
    
    # 现代SSL配置
    ssl_protocols TLSv1.2 TLSv1.3;
    ssl_ciphers ECDHE-ECDSA-AES128-GCM-SHA256:ECDHE-RSA-AES128-GCM-SHA256:ECDHE-ECDSA-AES256-GCM-SHA384:ECDHE-RSA-AES256-GCM-SHA384;
    ssl_prefer_server_ciphers off;
    
    # HSTS
    add_header Strict-Transport-Security "max-age=63072000" always;
    
    # 根目录
    root /var/www/$domain;
    index index.html index.php;
    
    # 日志
    access_log /var/log/nginx/${domain}_access.log main;
    error_log /var/log/nginx/${domain}_error.log;
    
    # 限流
    limit_req zone=api burst=200 nodelay;
    limit_conn conn 20;
    
    # 静态文件缓存
    location ~* \.(jpg|jpeg|png|gif|ico|svg|css|js|woff|woff2|ttf|eot)$ {
        expires 1y;
        add_header Cache-Control "public, no-transform";
        access_log off;
        
        # 开启gzip
        gzip_static on;
    }
    
    # API接口代理
    location /api/ {
        # 限流
        limit_req zone=api burst=50 nodelay;
        
        # 代理配置
        proxy_pass http://backend;
        proxy_set_header Host \$host;
        proxy_set_header X-Real-IP \$remote_addr;
        proxy_set_header X-Forwarded-For \$proxy_add_x_forwarded_for;
        proxy_set_header X-Forwarded-Proto \$scheme;
        
        # 缓存配置
        proxy_cache proxy_cache;
        proxy_cache_key \$scheme\$proxy_host\$request_uri;
        proxy_cache_valid 200 302 10m;
        proxy_cache_valid 404 1m;
        proxy_cache_use_stale error timeout invalid_header updating;
        
        # 健康检查
        proxy_next_upstream error timeout invalid_header http_500 http_502 http_503 http_504;
    }
    
    # PHP处理
    location ~ \.php$ {
        try_files \$uri =404;
        
        fastcgi_pass unix:/var/run/php/php-fpm.sock;
        fastcgi_index index.php;
        fastcgi_param SCRIPT_FILENAME \$document_root\$fastcgi_script_name;
        include fastcgi_params;
        
        # FastCGI缓存
        fastcgi_cache fastcgi_cache;
        fastcgi_cache_key \$scheme\$request_method\$host\$request_uri;
        fastcgi_cache_valid 200 301 302 1h;
        fastcgi_cache_use_stale error timeout invalid_header updating;
        
        # 缓存控制
        fastcgi_cache_bypass \$http_pragma \$http_authorization;
        fastcgi_no_cache \$http_pragma \$http_authorization;
    }
    
    # 安全配置
    location ~ /\. {
        deny all;
        access_log off;
        log_not_found off;
    }
    
    location ~ ~$ {
        deny all;
        access_log off;
        log_not_found off;
    }
    
    # robots.txt
    location = /robots.txt {
        allow all;
        log_not_found off;
        access_log off;
    }
    
    # favicon.ico
    location = /favicon.ico {
        log_not_found off;
        access_log off;
    }
}
EOF

    # 启用站点
    ln -sf "/etc/nginx/sites-available/$domain" "/etc/nginx/sites-enabled/$domain"
    echo "站点 $domain 配置创建完成"
}

# 性能监控脚本
create_nginx_monitor() {
    cat > /usr/local/bin/nginx-monitor.sh << 'EOF'
#!/bin/bash
# Nginx性能监控脚本

NGINX_STATUS_URL="http://localhost/nginx_status"
LOG_FILE="/var/log/nginx/performance.log"

# 获取Nginx状态
get_nginx_stats() {
    local timestamp=$(date '+%Y-%m-%d %H:%M:%S')
    
    if ! curl -s "$NGINX_STATUS_URL" > /dev/null 2>&1; then
        echo "❌ Nginx状态页面不可访问"
        return 1
    fi
    
    local stats=$(curl -s "$NGINX_STATUS_URL")
    
    # 解析状态信息
    local active_connections=$(echo "$stats" | grep "Active connections:" | awk '{print $3}')
    local accepts=$(echo "$stats" | sed -n '3p' | awk '{print $1}')
    local handled=$(echo "$stats" | sed -n '3p' | awk '{print $2}')
    local requests=$(echo "$stats" | sed -n '3p' | awk '{print $3}')
    local reading=$(echo "$stats" | grep "Reading:" | awk '{print $2}')
    local writing=$(echo "$stats" | grep "Writing:" | awk '{print $4}')
    local waiting=$(echo "$stats" | grep "Waiting:" | awk '{print $6}')
    
    # 记录到日志
    echo "$timestamp,active:$active_connections,accepts:$accepts,handled:$handled,requests:$requests,reading:$reading,writing:$writing,waiting:$waiting" >> "$LOG_FILE"
    
    # 输出到终端
    echo "[$timestamp] 活跃连接: $active_connections, 等待: $waiting, 读: $reading, 写: $writing"
}

# 检查性能指标
check_performance() {
    local active_connections=$(curl -s "$NGINX_STATUS_URL" | grep "Active connections:" | awk '{print $3}')
    local waiting=$(curl -s "$NGINX_STATUS_URL" | grep "Waiting:" | awk '{print $6}')
    
    # 连接数告警
    if [[ $active_connections -gt 5000 ]]; then
        echo "🚨 警告: 活跃连接数过高 ($active_connections)"
        # 这里可以添加告警通知逻辑
    fi
    
    # 等待连接告警
    if [[ $waiting -gt 1000 ]]; then
        echo "⚠️  注意: 等待连接数较高 ($waiting)"
    fi
    
    # 检查错误日志
    local error_count=$(tail -n 100 /var/log/nginx/error.log | grep "$(date '+%Y/%m/%d')" | wc -l)
    if [[ $error_count -gt 10 ]]; then
        echo "🚨 警告: 今日错误日志条数过多 ($error_count)"
    fi
}

# 生成性能报告
generate_report() {
    local period=${1:-1} # 默认分析最近1小时
    local cutoff_time=$(date -d "$period hour ago" '+%Y-%m-%d %H:%M:%S')
    
    echo "=== Nginx性能报告 (最近${period}小时) ==="
    echo "报告时间: $(date)"
    echo
    
    if [[ ! -f "$LOG_FILE" ]]; then
        echo "📋 暂无性能数据"
        return
    fi
    
    # 分析性能数据
    awk -F',' -v cutoff="$cutoff_time" '
    BEGIN {
        max_active = 0
        total_requests = 0
        count = 0
    }
    $1 >= cutoff {
        count++
        split($2, active, ":")
        if (active[2] > max_active) max_active = active[2]
        
        split($5, requests, ":")
        total_requests += requests[2]
    }
    END {
        if (count > 0) {
            printf "📊 统计数据:\n"
            printf "  - 数据点数量: %d\n", count
            printf "  - 最大活跃连接: %d\n", max_active
            printf "  - 平均每分钟请求: %.2f\n", total_requests/(count/60)
        }
    }' "$LOG_FILE"
}

# 主程序
case "$1" in
    "stats")
        get_nginx_stats
        ;;
    "check")
        check_performance
        ;;
    "report")
        generate_report "$2"
        ;;
    "watch")
        echo "开始实时监控Nginx状态 (Ctrl+C退出)"
        while true; do
            get_nginx_stats
            sleep 10
        done
        ;;
    *)
        echo "用法: $0 {stats|check|report [hours]|watch}"
        echo "  stats  - 获取当前状态"
        echo "  check  - 检查性能指标"
        echo "  report - 生成性能报告"
        echo "  watch  - 实时监控"
        exit 1
        ;;
esac
EOF

    chmod +x /usr/local/bin/nginx-monitor.sh
    
    # 配置Nginx状态页面
    cat > /etc/nginx/conf.d/status.conf << 'EOF'
server {
    listen 127.0.0.1:80;
    server_name localhost;
    
    location /nginx_status {
        stub_status on;
        access_log off;
        allow 127.0.0.1;
        deny all;
    }
}
EOF

    echo "Nginx监控脚本创建完成"
}

# 自动化部署与配置
deploy_nginx_cluster() {
    local nodes=("nginx1" "nginx2" "nginx3")
    local vip="192.168.1.100"
    
    echo "=== Nginx集群部署 ==="
    
    for node in "${nodes[@]}"; do
        ssh "$node" << 'EOF'
# 安装Nginx
yum install -y epel-release
yum install -y nginx

# 创建必要目录
mkdir -p /var/cache/nginx/{proxy,fastcgi}
mkdir -p /var/www
mkdir -p /etc/nginx/sites-{available,enabled}

# 设置权限
chown -R nginx:nginx /var/cache/nginx
chown -R nginx:nginx /var/www
EOF
    done
    
    # 主节点配置
    ssh nginx1 << EOF
# 配置keepalived主节点
yum install -y keepalived

cat > /etc/keepalived/keepalived.conf << 'KEEPALIVED_MASTER'
! Configuration File for keepalived

global_defs {
   router_id NGINX_MASTER
}

vrrp_script chk_nginx {
    script "/usr/local/bin/check_nginx.sh"
    interval 2
    weight -2
    fall 3
    rise 2
}

vrrp_instance VI_1 {
    state MASTER
    interface eth0
    virtual_router_id 51
    priority 100
    advert_int 1
    authentication {
        auth_type PASS
        auth_pass nginx123
    }
    virtual_ipaddress {
        $vip
    }
    track_script {
        chk_nginx
    }
}
KEEPALIVED_MASTER

# Nginx健康检查脚本
cat > /usr/local/bin/check_nginx.sh << 'CHECK_NGINX'
#!/bin/bash
if pgrep nginx > /dev/null; then
    exit 0
else
    exit 1
fi
CHECK_NGINX

chmod +x /usr/local/bin/check_nginx.sh
systemctl enable --now keepalived
EOF

    # 备节点配置
    for node in nginx2 nginx3; do
        ssh "$node" << EOF
# 配置keepalived备节点
yum install -y keepalived

cat > /etc/keepalived/keepalived.conf << 'KEEPALIVED_BACKUP'
! Configuration File for keepalived

global_defs {
   router_id NGINX_BACKUP
}

vrrp_script chk_nginx {
    script "/usr/local/bin/check_nginx.sh"
    interval 2
    weight -2
    fall 3
    rise 2
}

vrrp_instance VI_1 {
    state BACKUP
    interface eth0
    virtual_router_id 51
    priority 90
    advert_int 1
    authentication {
        auth_type PASS
        auth_pass nginx123
    }
    virtual_ipaddress {
        $vip
    }
    track_script {
        chk_nginx
    }
}
KEEPALIVED_BACKUP

# 健康检查脚本
cat > /usr/local/bin/check_nginx.sh << 'CHECK_NGINX'
#!/bin/bash
if pgrep nginx > /dev/null; then
    exit 0
else
    exit 1
fi
CHECK_NGINX

chmod +x /usr/local/bin/check_nginx.sh
systemctl enable --now keepalived
EOF
    done
    
    echo "Nginx集群部署完成，VIP: $vip"
}

# 执行优化
optimize_system_for_nginx
create_optimized_nginx_conf
create_nginx_monitor
echo "Nginx高性能配置完成"
```

### 动态负载均衡
```bash
# 动态upstream管理
setup_dynamic_upstream() {
    cat > /usr/local/bin/nginx-upstream-manager.py << 'EOF'
#!/usr/bin/env python3
import requests
import json
import argparse
import time
from typing import List, Dict

class NginxUpstreamManager:
    def __init__(self, nginx_plus_api: str):
        """
        Nginx Plus API管理器
        :param nginx_plus_api: Nginx Plus API地址
        """
        self.api_base = nginx_plus_api.rstrip('/')
        
    def get_upstreams(self) -> Dict:
        """获取所有upstream配置"""
        try:
            response = requests.get(f"{self.api_base}/upstreams")
            return response.json()
        except Exception as e:
            print(f"获取upstream失败: {e}")
            return {}
    
    def get_upstream_servers(self, upstream_name: str) -> List[Dict]:
        """获取指定upstream的服务器列表"""
        try:
            response = requests.get(f"{self.api_base}/upstreams/{upstream_name}/servers")
            return response.json()
        except Exception as e:
            print(f"获取upstream {upstream_name} 服务器失败: {e}")
            return []
    
    def add_server(self, upstream_name: str, server_config: Dict):
        """添加服务器到upstream"""
        try:
            response = requests.post(
                f"{self.api_base}/upstreams/{upstream_name}/servers",
                json=server_config
            )
            if response.status_code == 201:
                print(f"✅ 服务器 {server_config['server']} 添加成功")
                return True
            else:
                print(f"❌ 添加服务器失败: {response.text}")
                return False
        except Exception as e:
            print(f"添加服务器异常: {e}")
            return False
    
    def remove_server(self, upstream_name: str, server_id: int):
        """从upstream移除服务器"""
        try:
            response = requests.delete(
                f"{self.api_base}/upstreams/{upstream_name}/servers/{server_id}"
            )
            if response.status_code == 200:
                print(f"✅ 服务器ID {server_id} 移除成功")
                return True
            else:
                print(f"❌ 移除服务器失败: {response.text}")
                return False
        except Exception as e:
            print(f"移除服务器异常: {e}")
            return False
    
    def update_server_weight(self, upstream_name: str, server_id: int, weight: int):
        """更新服务器权重"""
        try:
            response = requests.patch(
                f"{self.api_base}/upstreams/{upstream_name}/servers/{server_id}",
                json={"weight": weight}
            )
            if response.status_code == 200:
                print(f"✅ 服务器ID {server_id} 权重更新为 {weight}")
                return True
            else:
                print(f"❌ 更新权重失败: {response.text}")
                return False
        except Exception as e:
            print(f"更新权重异常: {e}")
            return False
    
    def enable_server(self, upstream_name: str, server_id: int):
        """启用服务器"""
        return self._toggle_server(upstream_name, server_id, "up")
    
    def disable_server(self, upstream_name: str, server_id: int):
        """禁用服务器"""
        return self._toggle_server(upstream_name, server_id, "down")
    
    def _toggle_server(self, upstream_name: str, server_id: int, state: str):
        """切换服务器状态"""
        try:
            response = requests.patch(
                f"{self.api_base}/upstreams/{upstream_name}/servers/{server_id}",
                json={state: True}
            )
            if response.status_code == 200:
                action = "启用" if state == "up" else "禁用"
                print(f"✅ 服务器ID {server_id} {action}成功")
                return True
            else:
                print(f"❌ 切换服务器状态失败: {response.text}")
                return False
        except Exception as e:
            print(f"切换服务器状态异常: {e}")
            return False
    
    def health_check_all(self):
        """健康检查所有upstream"""
        upstreams = self.get_upstreams()
        
        for upstream_name in upstreams.keys():
            servers = self.get_upstream_servers(upstream_name)
            
            print(f"\n📊 Upstream: {upstream_name}")
            print("-" * 50)
            
            for server in servers:
                status_icon = "🟢" if server.get('state') == 'up' else "🔴"
                health_icon = "💚" if server.get('health_checks', {}).get('last_passed') else "💔"
                
                print(f"{status_icon}{health_icon} {server['server']} "
                      f"(权重: {server.get('weight', 1)}, "
                      f"请求数: {server.get('requests', 0)})")
    
    def auto_scale(self, upstream_name: str, target_rps: int = 1000):
        """自动扩缩容"""
        servers = self.get_upstream_servers(upstream_name)
        active_servers = [s for s in servers if s.get('state') == 'up']
        
        # 计算当前总RPS
        total_requests = sum(s.get('requests', 0) for s in active_servers)
        current_rps = total_requests / 60  # 简化计算
        
        print(f"当前RPS: {current_rps:.2f}, 目标RPS: {target_rps}")
        
        if current_rps > target_rps * 0.8:  # 80%阈值扩容
            # 需要扩容
            down_servers = [s for s in servers if s.get('state') == 'down']
            if down_servers:
                server_to_enable = down_servers[0]
                self.enable_server(upstream_name, server_to_enable['id'])
                print(f"🔥 负载过高，启用服务器 {server_to_enable['server']}")
        
        elif current_rps < target_rps * 0.3 and len(active_servers) > 1:  # 30%阈值缩容
            # 需要缩容
            if len(active_servers) > 1:
                server_to_disable = active_servers[-1]  # 禁用最后一个
                self.disable_server(upstream_name, server_to_disable['id'])
                print(f"📉 负载较低，禁用服务器 {server_to_disable['server']}")

# Nginx配置生成器
class NginxConfigGenerator:
    def __init__(self):
        self.upstreams = {}
        
    def add_upstream(self, name: str, servers: List[str], **kwargs):
        """添加upstream配置"""
        self.upstreams[name] = {
            'servers': servers,
            'method': kwargs.get('method', 'least_conn'),
            'keepalive': kwargs.get('keepalive', 32),
            'health_check': kwargs.get('health_check', False)
        }
    
    def generate_config(self) -> str:
        """生成Nginx配置"""
        config = []
        
        for name, config_data in self.upstreams.items():
            config.append(f"upstream {name} {{")
            config.append(f"    {config_data['method']};")
            
            for server in config_data['servers']:
                config.append(f"    server {server};")
            
            config.append(f"    keepalive {config_data['keepalive']};")
            
            if config_data['health_check']:
                config.append("    health_check;")
            
            config.append("}\n")
        
        return "\n".join(config)

if __name__ == "__main__":
    parser = argparse.ArgumentParser(description='Nginx Upstream管理工具')
    parser.add_argument('--api', default='http://localhost:8080/api/6', help='Nginx Plus API地址')
    parser.add_argument('--action', choices=['list', 'add', 'remove', 'weight', 'enable', 'disable', 'health', 'scale'])
    parser.add_argument('--upstream', help='Upstream名称')
    parser.add_argument('--server', help='服务器地址')
    parser.add_argument('--server-id', type=int, help='服务器ID')
    parser.add_argument('--weight', type=int, help='服务器权重')
    parser.add_argument('--target-rps', type=int, default=1000, help='目标RPS')
    
    args = parser.parse_args()
    
    manager = NginxUpstreamManager(args.api)
    
    if args.action == 'list':
        upstreams = manager.get_upstreams()
        print("🌐 Upstream列表:")
        for name in upstreams.keys():
            print(f"  - {name}")
    
    elif args.action == 'health':
        manager.health_check_all()
    
    elif args.action == 'scale' and args.upstream:
        manager.auto_scale(args.upstream, args.target_rps)
    
    elif args.action == 'add' and args.upstream and args.server:
        server_config = {
            "server": args.server,
            "weight": args.weight or 1
        }
        manager.add_server(args.upstream, server_config)
    
    elif args.action == 'remove' and args.upstream and args.server_id:
        manager.remove_server(args.upstream, args.server_id)
    
    elif args.action == 'weight' and args.upstream and args.server_id and args.weight:
        manager.update_server_weight(args.upstream, args.server_id, args.weight)
    
    elif args.action == 'enable' and args.upstream and args.server_id:
        manager.enable_server(args.upstream, args.server_id)
    
    elif args.action == 'disable' and args.upstream and args.server_id:
        manager.disable_server(args.upstream, args.server_id)
    
    else:
        print("❌ 参数不完整或无效")
        parser.print_help()
EOF

    chmod +x /usr/local/bin/nginx-upstream-manager.py
    echo "Nginx动态upstream管理工具创建完成"
}

# 创建动态负载均衡
setup_dynamic_upstream
```

## Apache高可用配置

### MPM模块优化
```bash
# Apache高性能配置
optimize_apache_performance() {
    echo "=== Apache性能优化 ==="
    
    # 系统参数调优（复用前面的系统优化）
    optimize_system_for_nginx
    
    # Apache主配置优化
    cat > /etc/httpd/conf/httpd.conf << 'EOF'
# Apache高性能配置

# 基础设置
ServerRoot "/etc/httpd"
Listen 80
Listen 443

# 模块加载
LoadModule rewrite_module modules/mod_rewrite.so
LoadModule ssl_module modules/mod_ssl.so
LoadModule status_module modules/mod_status.so
LoadModule info_module modules/mod_info.so
LoadModule headers_module modules/mod_headers.so
LoadModule deflate_module modules/mod_deflate.so
LoadModule expires_module modules/mod_expires.so
LoadModule cache_module modules/mod_cache.so
LoadModule cache_disk_module modules/mod_cache_disk.so

# MPM Event配置（推荐）
LoadModule mpm_event_module modules/mod_mpm_event.so

<IfModule mpm_event_module>
    StartServers             3
    MinSpareThreads          75
    MaxSpareThreads         250
    ThreadsPerChild          64
    MaxRequestWorkers      1600
    MaxConnectionsPerChild 1000
    ServerLimit              25
    AsyncRequestWorkerFactor 2
</IfModule>

# 服务器信息
ServerAdmin admin@example.com
ServerName localhost

# 目录配置
DocumentRoot "/var/www/html"

<Directory />
    AllowOverride none
    Require all denied
</Directory>

<Directory "/var/www/html">
    Options Indexes FollowSymLinks
    AllowOverride All
    Require all granted
</Directory>

# 文件类型
<IfModule mod_mime.c>
    TypesConfig /etc/mime.types
    AddType application/x-compress .Z
    AddType application/x-gzip .gz .tgz
    AddOutputFilter DEFLATE js css html xml
</IfModule>

# 性能优化
KeepAlive On
MaxKeepAliveRequests 500
KeepAliveTimeout 5

# 超时设置
Timeout 60
RequestReadTimeout header=20-40,MinRate=500 body=20,MinRate=500

# 缓存配置
<IfModule mod_cache.c>
    CacheRoot /var/cache/httpd
    CacheEnable disk /
    CacheDirLevels 2
    CacheDirLength 1
    CacheMaxFileSize 64000000
    CacheIgnoreNoLastMod On
</IfModule>

# 压缩配置
<IfModule mod_deflate.c>
    SetOutputFilter DEFLATE
    SetEnvIfNoCase Request_URI \
        \.(?:gif|jpe?g|png|ico)$ no-gzip dont-vary
    SetEnvIfNoCase Request_URI \
        \.(?:exe|t?gz|zip|bz2|sit|rar)$ no-gzip dont-vary
    DeflateCompressionLevel 6
    DeflateMemLevel 9
    DeflateWindowSize 15
</IfModule>

# 过期头设置
<IfModule mod_expires.c>
    ExpiresActive On
    ExpiresByType image/gif "access plus 1 month"
    ExpiresByType image/png "access plus 1 month"
    ExpiresByType image/jpeg "access plus 1 month"
    ExpiresByType text/css "access plus 1 month"
    ExpiresByType application/javascript "access plus 1 month"
    ExpiresByType text/html "access plus 1 hour"
</IfModule>

# 安全头
<IfModule mod_headers.c>
    Header always set X-Frame-Options DENY
    Header always set X-Content-Type-Options nosniff
    Header always set X-XSS-Protection "1; mode=block"
    Header always set Strict-Transport-Security "max-age=31536000; includeSubDomains"
</IfModule>

# 状态页面
<Location "/server-status">
    SetHandler server-status
    Require ip 127.0.0.1
    Require ip 192.168.1
</Location>

<Location "/server-info">
    SetHandler server-info
    Require ip 127.0.0.1
    Require ip 192.168.1
</Location>

ExtendedStatus On

# 日志配置
ErrorLog logs/error_log
LogLevel warn

LogFormat "%h %l %u %t \"%r\" %>s %O \"%{Referer}i\" \"%{User-Agent}i\" %D" combined
CustomLog logs/access_log combined

# 包含虚拟主机
IncludeOptional conf.d/*.conf
EOF

    # 创建虚拟主机模板
    create_apache_vhost_template() {
        local domain=$1
        local document_root="/var/www/$domain"
        
        cat > "/etc/httpd/conf.d/$domain.conf" << EOF
# $domain 虚拟主机配置

<VirtualHost *:80>
    ServerName $domain
    ServerAlias www.$domain
    DocumentRoot $document_root
    
    # 重定向到HTTPS
    RewriteEngine On
    RewriteCond %{HTTPS} off
    RewriteRule ^(.*)$ https://%{HTTP_HOST}%{REQUEST_URI} [R=301,L]
</VirtualHost>

<VirtualHost *:443>
    ServerName $domain
    ServerAlias www.$domain
    DocumentRoot $document_root
    
    # SSL配置
    SSLEngine on
    SSLCertificateFile /etc/ssl/certs/$domain.crt
    SSLCertificateKeyFile /etc/ssl/private/$domain.key
    
    # SSL协议和加密套件
    SSLProtocol all -SSLv3 -TLSv1 -TLSv1.1
    SSLCipherSuite ECDHE-ECDSA-AES128-GCM-SHA256:ECDHE-RSA-AES128-GCM-SHA256:ECDHE-ECDSA-AES256-GCM-SHA384:ECDHE-RSA-AES256-GCM-SHA384
    SSLHonorCipherOrder off
    
    # 日志
    ErrorLog logs/${domain}_error.log
    CustomLog logs/${domain}_access.log combined
    
    # 缓存控制
    <LocationMatch "\.(css|js|png|jpg|jpeg|gif|ico|svg)$">
        ExpiresActive On
        ExpiresDefault "access plus 1 year"
        Header append Cache-Control "public"
    </LocationMatch>
    
    # PHP处理（如果需要）
    <FilesMatch \.php$>
        SetHandler "proxy:unix:/var/run/php-fpm/www.sock|fcgi://localhost"
    </FilesMatch>
    
    # 安全配置
    <Files ".ht*">
        Require all denied
    </Files>
    
    <Files "*.log">
        Require all denied
    </Files>
</VirtualHost>
EOF

        mkdir -p "$document_root"
        chown -R apache:apache "$document_root"
        echo "虚拟主机 $domain 配置创建完成"
    }
    
    echo "Apache高性能配置完成"
}

# Apache集群配置
setup_apache_cluster() {
    local nodes=("apache1" "apache2" "apache3")
    local load_balancer="lb1"
    
    echo "=== Apache集群配置 ==="
    
    # 后端Apache节点配置
    for node in "${nodes[@]}"; do
        ssh "$node" << 'EOF'
# 安装Apache
yum install -y httpd mod_ssl

# 创建必要目录
mkdir -p /var/cache/httpd
mkdir -p /var/www

# 设置权限
chown -R apache:apache /var/cache/httpd
chown -R apache:apache /var/www

# 启动服务
systemctl enable --now httpd
EOF
    done
    
    # 负载均衡器配置（使用HAProxy）
    ssh "$load_balancer" << 'EOF'
# 安装HAProxy
yum install -y haproxy

cat > /etc/haproxy/haproxy.cfg << 'HAPROXY_CONF'
global
    log stdout local0
    chroot /var/lib/haproxy
    stats socket /run/haproxy/admin.sock mode 660 level admin
    stats timeout 30s
    user haproxy
    group haproxy
    daemon

defaults
    mode http
    log global
    option httplog
    option dontlognull
    option log-health-checks
    option forwardfor
    option http-server-close
    option redispatch
    retries 3
    timeout connect 5000
    timeout client 50000
    timeout server 50000

# 统计页面
stats enable
stats uri /haproxy?stats
stats refresh 30s
stats admin if TRUE

# 前端配置
frontend http_frontend
    bind *:80
    redirect scheme https if !{ ssl_fc }

frontend https_frontend
    bind *:443 ssl crt /etc/ssl/certs/server.pem
    
    # 健康检查
    option httpchk GET /health
    
    # 根据域名路由
    acl api_request hdr_beg(host) -i api.
    acl static_request path_beg /static/
    
    use_backend api_servers if api_request
    use_backend static_servers if static_request
    default_backend web_servers

# 后端配置
backend web_servers
    balance roundrobin
    option httpchk GET /health
    http-check expect status 200
    
    server apache1 apache1:80 check
    server apache2 apache2:80 check
    server apache3 apache3:80 check backup

backend api_servers
    balance leastconn
    option httpchk GET /api/health
    http-check expect status 200
    
    server apache1 apache1:80 check
    server apache2 apache2:80 check

backend static_servers
    balance source
    option httpchk GET /static/health.txt
    
    server apache1 apache1:80 check
    server apache2 apache2:80 check
    server apache3 apache3:80 check
HAPROXY_CONF

systemctl enable --now haproxy
EOF

    echo "Apache集群配置完成"
}

# 执行Apache优化
optimize_apache_performance
echo "Apache配置优化完成"
```

## Envoy代理高级配置

### 服务网格代理
```bash
# Envoy高级配置
setup_envoy_proxy() {
    cat > /etc/envoy/envoy.yaml << 'EOF'
# Envoy高级配置
admin:
  access_log_path: /tmp/admin_access.log
  address:
    socket_address:
      protocol: TCP
      address: 127.0.0.1
      port_value: 9901

static_resources:
  listeners:
  - name: listener_0
    address:
      socket_address:
        protocol: TCP
        address: 0.0.0.0
        port_value: 10000
    
    filter_chains:
    - filters:
      - name: envoy.filters.network.http_connection_manager
        typed_config:
          "@type": type.googleapis.com/envoy.extensions.filters.network.http_connection_manager.v3.HttpConnectionManager
          stat_prefix: ingress_http
          
          # 访问日志
          access_log:
          - name: envoy.access_loggers.file
            typed_config:
              "@type": type.googleapis.com/envoy.extensions.access_loggers.file.v3.FileAccessLog
              path: /var/log/envoy/access.log
              format: |
                [%START_TIME%] "%REQ(:METHOD)% %REQ(X-ENVOY-ORIGINAL-PATH?:PATH)% %PROTOCOL%"
                %RESPONSE_CODE% %RESPONSE_FLAGS% %BYTES_RECEIVED% %BYTES_SENT%
                %DURATION% %RESP(X-ENVOY-UPSTREAM-SERVICE-TIME)% "%REQ(X-FORWARDED-FOR)%"
                "%REQ(USER-AGENT)%" "%REQ(X-REQUEST-ID)%" "%REQ(:AUTHORITY)%" "%UPSTREAM_HOST%"
          
          # 路由配置
          route_config:
            name: local_route
            virtual_hosts:
            - name: local_service
              domains: ["*"]
              routes:
              # API路由
              - match:
                  prefix: "/api/"
                route:
                  cluster: api_cluster
                  timeout: 30s
                  retry_policy:
                    retry_on: "5xx"
                    num_retries: 3
                    per_try_timeout: 10s
              
              # 静态文件路由
              - match:
                  prefix: "/static/"
                route:
                  cluster: static_cluster
                  timeout: 60s
              
              # 默认路由
              - match:
                  prefix: "/"
                route:
                  cluster: web_cluster
                  timeout: 15s
              
              # 跨域配置
              cors:
                allow_origin_string_match:
                - prefix: "*"
                allow_methods: GET, PUT, DELETE, POST, OPTIONS
                allow_headers: keep-alive,user-agent,cache-control,content-type,content-transfer-encoding,x-accept-content-transfer-encoding,x-accept-response-streaming,x-user-agent,x-grpc-web,grpc-timeout
                max_age: "1728000"
                expose_headers: grpc-status,grpc-message
          
          # HTTP过滤器
          http_filters:
          # 限流过滤器
          - name: envoy.filters.http.local_ratelimit
            typed_config:
              "@type": type.googleapis.com/udpa.type.v1.TypedStruct
              type_url: type.googleapis.com/envoy.extensions.filters.http.local_ratelimit.v3.LocalRateLimit
              value:
                stat_prefix: http_local_rate_limiter
                token_bucket:
                  max_tokens: 1000
                  tokens_per_fill: 1000
                  fill_interval: 1s
                filter_enabled:
                  runtime_key: test_enabled
                  default_value:
                    numerator: 100
                    denominator: HUNDRED
                filter_enforced:
                  runtime_key: test_enforced
                  default_value:
                    numerator: 100
                    denominator: HUNDRED
                response_headers_to_add:
                - append: false
                  header:
                    key: x-local-rate-limit
                    value: 'true'
          
          # gRPC-Web过滤器
          - name: envoy.filters.http.grpc_web
          
          # CORS过滤器
          - name: envoy.filters.http.cors
          
          # 路由过滤器
          - name: envoy.filters.http.router

  clusters:
  # API集群
  - name: api_cluster
    connect_timeout: 0.25s
    type: LOGICAL_DNS
    dns_lookup_family: V4_ONLY
    lb_policy: LEAST_REQUEST
    
    # 健康检查
    health_checks:
    - timeout: 1s
      interval: 10s
      unhealthy_threshold: 3
      healthy_threshold: 2
      http_health_check:
        path: "/api/health"
        request_headers_to_add:
        - header:
            key: x-envoy-livenessprobe
            value: healthcheck
    
    # 上游连接池
    upstream_connection_options:
      tcp_keepalive:
        keepalive_probes: 3
        keepalive_time: 300
        keepalive_interval: 30
    
    load_assignment:
      cluster_name: api_cluster
      endpoints:
      - lb_endpoints:
        - endpoint:
            address:
              socket_address:
                address: api1.example.com
                port_value: 8080
        - endpoint:
            address:
              socket_address:
                address: api2.example.com
                port_value: 8080
        - endpoint:
            address:
              socket_address:
                address: api3.example.com
                port_value: 8080
  
  # Web集群
  - name: web_cluster
    connect_timeout: 0.25s
    type: LOGICAL_DNS
    dns_lookup_family: V4_ONLY
    lb_policy: ROUND_ROBIN
    
    load_assignment:
      cluster_name: web_cluster
      endpoints:
      - lb_endpoints:
        - endpoint:
            address:
              socket_address:
                address: web1.example.com
                port_value: 80
        - endpoint:
            address:
              socket_address:
                address: web2.example.com
                port_value: 80
  
  # 静态文件集群
  - name: static_cluster
    connect_timeout: 0.25s
    type: LOGICAL_DNS
    dns_lookup_family: V4_ONLY
    lb_policy: ROUND_ROBIN
    
    load_assignment:
      cluster_name: static_cluster
      endpoints:
      - lb_endpoints:
        - endpoint:
            address:
              socket_address:
                address: static1.example.com
                port_value: 80
        - endpoint:
            address:
              socket_address:
                address: static2.example.com
                port_value: 80
EOF

    # Envoy管理脚本
    cat > /usr/local/bin/envoy-manager.py << 'EOF'
#!/usr/bin/env python3
import requests
import json
import argparse
from typing import Dict, List

class EnvoyManager:
    def __init__(self, admin_url: str = "http://localhost:9901"):
        self.admin_url = admin_url.rstrip('/')
    
    def get_stats(self) -> Dict:
        """获取Envoy统计信息"""
        try:
            response = requests.get(f"{self.admin_url}/stats?format=json")
            return response.json()
        except Exception as e:
            print(f"获取统计信息失败: {e}")
            return {}
    
    def get_clusters(self) -> Dict:
        """获取集群信息"""
        try:
            response = requests.get(f"{self.admin_url}/clusters?format=json")
            return response.json()
        except Exception as e:
            print(f"获取集群信息失败: {e}")
            return {}
    
    def get_listeners(self) -> Dict:
        """获取监听器信息"""
        try:
            response = requests.get(f"{self.admin_url}/listeners?format=json")
            return response.json()
        except Exception as e:
            print(f"获取监听器信息失败: {e}")
            return {}
    
    def drain_listeners(self):
        """排空监听器"""
        try:
            response = requests.post(f"{self.admin_url}/drain_listeners")
            if response.status_code == 200:
                print("✅ 监听器排空成功")
            else:
                print(f"❌ 监听器排空失败: {response.text}")
        except Exception as e:
            print(f"排空监听器异常: {e}")
    
    def reset_counters(self):
        """重置计数器"""
        try:
            response = requests.post(f"{self.admin_url}/reset_counters")
            if response.status_code == 200:
                print("✅ 计数器重置成功")
            else:
                print(f"❌ 计数器重置失败: {response.text}")
        except Exception as e:
            print(f"重置计数器异常: {e}")
    
    def show_health_status(self):
        """显示健康状态"""
        clusters = self.get_clusters()
        
        print("🏥 集群健康状态:")
        print("-" * 60)
        
        for cluster_name, cluster_data in clusters.get('cluster_statuses', {}).items():
            print(f"\n📊 集群: {cluster_name}")
            
            for host in cluster_data.get('host_statuses', []):
                address = host.get('address', {})
                socket_address = address.get('socket_address', {})
                host_addr = f"{socket_address.get('address')}:{socket_address.get('port_value')}"
                
                health_flag = host.get('health_status', {}).get('eds_health_status', 'UNKNOWN')
                health_icon = "🟢" if health_flag == "HEALTHY" else "🔴"
                
                stats = host.get('stats', [])
                requests_total = next((s['value'] for s in stats if s['name'].endswith('.upstream_rq_total')), 0)
                
                print(f"  {health_icon} {host_addr} - 状态: {health_flag}, 请求数: {requests_total}")
    
    def show_performance_metrics(self):
        """显示性能指标"""
        stats = self.get_stats()
        
        key_metrics = [
            'http.inbound_0_0_0_0_10000.downstream_rq_total',
            'http.inbound_0_0_0_0_10000.downstream_rq_2xx',
            'http.inbound_0_0_0_0_10000.downstream_rq_4xx',
            'http.inbound_0_0_0_0_10000.downstream_rq_5xx',
            'cluster.api_cluster.upstream_rq_total',
            'cluster.api_cluster.upstream_rq_pending_total',
            'server.memory_allocated',
            'server.uptime'
        ]
        
        print("📈 性能指标:")
        print("-" * 40)
        
        for metric in key_metrics:
            value = stats.get('stats', {}).get(metric, 'N/A')
            print(f"{metric}: {value}")

if __name__ == "__main__":
    parser = argparse.ArgumentParser(description='Envoy管理工具')
    parser.add_argument('--admin-url', default='http://localhost:9901')
    parser.add_argument('--action', choices=['stats', 'clusters', 'health', 'metrics', 'drain', 'reset'])
    
    args = parser.parse_args()
    
    manager = EnvoyManager(args.admin_url)
    
    if args.action == 'stats':
        stats = manager.get_stats()
        print(json.dumps(stats, indent=2))
    
    elif args.action == 'clusters':
        clusters = manager.get_clusters()
        print(json.dumps(clusters, indent=2))
    
    elif args.action == 'health':
        manager.show_health_status()
    
    elif args.action == 'metrics':
        manager.show_performance_metrics()
    
    elif args.action == 'drain':
        manager.drain_listeners()
    
    elif args.action == 'reset':
        manager.reset_counters()
    
    else:
        print("请指定操作: --action {stats|clusters|health|metrics|drain|reset}")
EOF

    chmod +x /usr/local/bin/envoy-manager.py
    
    # 创建系统服务
    cat > /etc/systemd/system/envoy.service << 'EOF'
[Unit]
Description=Envoy Proxy
After=network.target

[Service]
Type=simple
User=envoy
Group=envoy
ExecStart=/usr/local/bin/envoy -c /etc/envoy/envoy.yaml
Restart=always
RestartSec=10
LimitNOFILE=65536

[Install]
WantedBy=multi-user.target
EOF

    # 创建用户和目录
    useradd -r -s /bin/false envoy
    mkdir -p /var/log/envoy
    chown -R envoy:envoy /var/log/envoy
    
    systemctl enable envoy
    echo "Envoy代理配置完成"
}

# 创建Envoy配置
setup_envoy_proxy
```

## 实战经验总结

### Web服务器选型指南
- **Nginx**: 高并发、反向代理、负载均衡首选
- **Apache**: 功能丰富、模块化、企业级稳定
- **Envoy**: 服务网格、云原生、可观测性强

### 性能调优关键点
1. **系统层面**: 文件描述符、网络参数、内存管理
2. **应用层面**: 工作进程数、连接池、缓存策略
3. **网络层面**: Keep-Alive、压缩、CDN加速

### 监控告警要点
- **连接数**: 活跃连接、等待连接趋势
- **响应时间**: P95延迟、上游响应时间
- **错误率**: 4xx/5xx错误比例变化
- **吞吐量**: QPS峰值、带宽使用率

Web服务器这门手艺，关键在于"稳准快"三字诀。系统调优要到位，配置参数要精准，监控告警要及时。掌握了这些精髓，就能在流量洪峰中稳如磐石！

## 故障排查与诊断

### 常见问题处理套路
```bash
# Web服务器故障诊断脚本
diagnose_web_server() {
    echo "=== Web服务器健康体检开始 ==="
    
    # 检查进程状态
    check_processes() {
        echo "👀 进程状态检查:"
        
        # Nginx进程
        if pgrep nginx > /dev/null; then
            echo "✅ Nginx进程正常"
            nginx_workers=$(pgrep nginx | wc -l)
            echo "   工作进程数: $nginx_workers"
        else
            echo "❌ Nginx进程异常"
        fi
        
        # Apache进程
        if pgrep httpd > /dev/null; then
            echo "✅ Apache进程正常"
            apache_workers=$(pgrep httpd | wc -l)
            echo "   工作进程数: $apache_workers"
        else
            echo "🔍 Apache未运行或进程名不匹配"
        fi
    }
    
    # 检查端口占用
    check_ports() {
        echo -e "\n🔌 端口占用检查:"
        
        ports=(80 443 8080 8443)
        for port in "${ports[@]}"; do
            if netstat -tuln | grep ":$port " > /dev/null; then
                process=$(lsof -ti:$port | head -1)
                if [[ -n "$process" ]]; then
                    proc_name=$(ps -p $process -o comm= 2>/dev/null)
                    echo "✅ 端口 $port: $proc_name (PID: $process)"
                else
                    echo "🔍 端口 $port: 已占用但无法识别进程"
                fi
            else
                echo "❌ 端口 $port: 未监听"
            fi
        done
    }
    
    # 检查配置文件语法
    check_config_syntax() {
        echo -e "\n📝 配置文件语法检查:"
        
        # Nginx配置检查
        if command -v nginx > /dev/null; then
            if nginx -t 2>/dev/null; then
                echo "✅ Nginx配置语法正确"
            else
                echo "❌ Nginx配置有语法错误:"
                nginx -t
            fi
        fi
        
        # Apache配置检查
        if command -v httpd > /dev/null; then
            if httpd -t 2>/dev/null; then
                echo "✅ Apache配置语法正确"
            else
                echo "❌ Apache配置有语法错误:"
                httpd -t
            fi
        fi
    }
    
    # 检查日志错误
    check_error_logs() {
        echo -e "\n📋 错误日志分析:"
        
        log_files=(
            "/var/log/nginx/error.log"
            "/var/log/httpd/error_log"
            "/var/log/apache2/error.log"
        )
        
        for log_file in "${log_files[@]}"; do
            if [[ -f "$log_file" ]]; then
                echo "🔍 分析 $log_file:"
                
                # 最近1小时的错误
                recent_errors=$(grep "$(date -d '1 hour ago' '+%Y/%m/%d %H')" "$log_file" 2>/dev/null | wc -l)
                echo "   最近1小时错误数: $recent_errors"
                
                # 常见错误类型统计
                if [[ $recent_errors -gt 0 ]]; then
                    echo "   错误类型分布:"
                    grep "$(date -d '1 hour ago' '+%Y/%m/%d %H')" "$log_file" 2>/dev/null | \
                    awk '{print $NF}' | sort | uniq -c | sort -rn | head -5 | \
                    while read count error; do
                        echo "     $error: $count次"
                    done
                fi
            fi
        done
    }
    
    # 检查系统资源
    check_system_resources() {
        echo -e "\n💻 系统资源检查:"
        
        # CPU使用率
        cpu_usage=$(top -bn1 | grep "Cpu(s)" | awk '{print $2}' | cut -d'%' -f1)
        echo "🧠 CPU使用率: ${cpu_usage}%"
        
        # 内存使用率
        memory_info=$(free | grep Mem)
        total_mem=$(echo $memory_info | awk '{print $2}')
        used_mem=$(echo $memory_info | awk '{print $3}')
        mem_usage=$(echo "scale=2; $used_mem * 100 / $total_mem" | bc)
        echo "🧠 内存使用率: ${mem_usage}%"
        
        # 磁盘使用率
        echo "💾 磁盘使用率:"
        df -h | grep -E '^/dev/' | awk '{print "   " $1 ": " $5}'
        
        # 文件描述符
        if [[ -f /proc/sys/fs/file-nr ]]; then
            file_nr=$(cat /proc/sys/fs/file-nr)
            current_files=$(echo $file_nr | awk '{print $1}')
            max_files=$(echo $file_nr | awk '{print $3}')
            fd_usage=$(echo "scale=2; $current_files * 100 / $max_files" | bc)
            echo "📁 文件描述符使用率: ${fd_usage}%"
        fi
    }
    
    # 检查网络连接
    check_network_connections() {
        echo -e "\n🌐 网络连接检查:"
        
        # TCP连接状态统计
        echo "📊 TCP连接状态分布:"
        netstat -an | awk '/^tcp/ {print $6}' | sort | uniq -c | sort -rn | \
        while read count state; do
            echo "   $state: $count"
        done
        
        # 活跃连接数
        active_connections=$(netstat -an | grep ESTABLISHED | wc -l)
        echo "🔗 活跃连接数: $active_connections"
        
        # TIME_WAIT连接数
        time_wait_connections=$(netstat -an | grep TIME_WAIT | wc -l)
        echo "⏰ TIME_WAIT连接数: $time_wait_connections"
        
        if [[ $time_wait_connections -gt 1000 ]]; then
            echo "⚠️  TIME_WAIT连接过多，可能需要调优"
        fi
    }
    
    # 执行所有检查
    check_processes
    check_ports
    check_config_syntax
    check_error_logs
    check_system_resources
    check_network_connections
    
    echo -e "\n=== 健康体检完成 ==="
}

# 性能瓶颈分析
analyze_performance_bottleneck() {
    echo "=== 性能瓶颈分析 ==="
    
    # 分析访问日志
    analyze_access_logs() {
        local log_file=${1:-"/var/log/nginx/access.log"}
        
        if [[ ! -f "$log_file" ]]; then
            echo "❌ 日志文件不存在: $log_file"
            return 1
        fi
        
        echo "📊 访问日志分析 ($log_file):"
        
        # QPS统计
        echo "📈 最近1小时QPS趋势:"
        tail -n 10000 "$log_file" | awk '{print $4}' | cut -d: -f1-2 | \
        sort | uniq -c | tail -10 | \
        while read count time; do
            echo "   $time: $count requests/min"
        done
        
        # 响应时间分析
        echo "⏱️  响应时间分析:"
        tail -n 1000 "$log_file" | awk '{print $(NF-1)}' | \
        awk '{
            sum += $1; 
            if($1 > max) max = $1; 
            if(min == "" || $1 < min) min = $1; 
            count++
        } 
        END {
            if(count > 0) {
                printf "   平均响应时间: %.3fs\n", sum/count
                printf "   最大响应时间: %.3fs\n", max
                printf "   最小响应时间: %.3fs\n", min
            }
        }'
        
        # 状态码分布
        echo "📋 HTTP状态码分布:"
        tail -n 1000 "$log_file" | awk '{print $9}' | sort | uniq -c | sort -rn | \
        while read count code; do
            echo "   HTTP $code: $count"
        done
        
        # 热门URL
        echo "🔥 热门URL TOP10:"
        tail -n 1000 "$log_file" | awk '{print $7}' | sort | uniq -c | sort -rn | head -10 | \
        while read count url; do
            echo "   $url: $count次"
        done
        
        # 慢请求分析
        echo "🐌 慢请求分析 (>2秒):"
        tail -n 1000 "$log_file" | awk '$NF > 2.0 {print $7, $NF"s"}' | \
        head -10 | while read url time; do
            echo "   $url: $time"
        done
    }
    
    # 系统性能指标采集
    collect_performance_metrics() {
        echo -e "\n📊 系统性能指标:"
        
        # CPU负载
        load_avg=$(uptime | awk -F'load average:' '{print $2}')
        echo "📈 系统负载: $load_avg"
        
        # CPU使用率详情
        echo "🧠 CPU使用率详情:"
        top -bn1 | head -5 | tail -1
        
        # 内存详情
        echo "💾 内存使用详情:"
        free -h
        
        # IO等待
        iostat_output=$(iostat 1 1 2>/dev/null | tail -n +4)
        if [[ -n "$iostat_output" ]]; then
            echo "💿 磁盘IO情况:"
            echo "$iostat_output"
        fi
        
        # 网络流量
        echo "🌐 网络接口流量:"
        cat /proc/net/dev | grep -E 'eth|ens|enp' | head -3
    }
    
    analyze_access_logs "/var/log/nginx/access.log"
    collect_performance_metrics
}

# 自动故障恢复脚本
auto_recovery_script() {
    cat > /usr/local/bin/web-server-recovery.sh << 'EOF'
#!/bin/bash
# Web服务器自动恢复脚本

LOG_FILE="/var/log/web-recovery.log"
ALERT_EMAIL="admin@example.com"

log_message() {
    echo "[$(date '+%Y-%m-%d %H:%M:%S')] $1" | tee -a "$LOG_FILE"
}

# 检查服务状态
check_service_health() {
    local service=$1
    local port=$2
    
    # 检查进程
    if ! pgrep "$service" > /dev/null; then
        log_message "❌ $service 进程不存在"
        return 1
    fi
    
    # 检查端口
    if ! netstat -tuln | grep ":$port " > /dev/null; then
        log_message "❌ $service 端口 $port 未监听"
        return 1
    fi
    
    # HTTP健康检查
    if ! curl -f -s "http://localhost:$port/health" > /dev/null 2>&1; then
        log_message "⚠️  $service HTTP健康检查失败"
        return 1
    fi
    
    return 0
}

# 重启服务
restart_service() {
    local service=$1
    
    log_message "🔄 正在重启 $service"
    
    systemctl restart "$service"
    sleep 5
    
    if systemctl is-active "$service" > /dev/null; then
        log_message "✅ $service 重启成功"
        # 发送恢复通知
        echo "$service 已自动恢复" | mail -s "服务恢复通知" "$ALERT_EMAIL"
        return 0
    else
        log_message "❌ $service 重启失败"
        # 发送告警
        echo "$service 重启失败，需要人工干预" | mail -s "服务故障告警" "$ALERT_EMAIL"
        return 1
    fi
}

# 清理资源
cleanup_resources() {
    log_message "🧹 开始清理系统资源"
    
    # 清理过期日志
    find /var/log -name "*.log" -mtime +7 -delete
    
    # 清理临时文件
    find /tmp -type f -atime +1 -delete
    
    # 清理缓存
    if command -v nginx > /dev/null; then
        find /var/cache/nginx -type f -mtime +1 -delete
    fi
    
    log_message "✅ 资源清理完成"
}

# 主监控循环
main_monitor() {
    services=(
        "nginx:80"
        "httpd:80"
    )
    
    for service_config in "${services[@]}"; do
        service=$(echo "$service_config" | cut -d: -f1)
        port=$(echo "$service_config" | cut -d: -f2)
        
        if ! check_service_health "$service" "$port"; then
            log_message "🚨 检测到 $service 服务异常"
            
            # 尝试重启
            if restart_service "$service"; then
                continue
            fi
            
            # 重启失败，尝试清理资源后再次重启
            cleanup_resources
            sleep 10
            
            if restart_service "$service"; then
                continue
            fi
            
            # 最终失败，记录日志
            log_message "💀 $service 自动恢复失败，需要人工处理"
        fi
    done
}

# 执行监控
case "$1" in
    "monitor")
        main_monitor
        ;;
    "restart")
        restart_service "$2"
        ;;
    "cleanup")
        cleanup_resources
        ;;
    *)
        echo "用法: $0 {monitor|restart <service>|cleanup}"
        exit 1
        ;;
esac
EOF

    chmod +x /usr/local/bin/web-server-recovery.sh
    
    # 添加定时任务
    cat > /etc/cron.d/web-recovery << 'EOF'
# Web服务器自动恢复监控
*/5 * * * * root /usr/local/bin/web-server-recovery.sh monitor
0 2 * * * root /usr/local/bin/web-server-recovery.sh cleanup
EOF

    echo "自动故障恢复脚本配置完成"
}

# 执行故障排查工具部署
diagnose_web_server
auto_recovery_script
```

## 性能压测与调优

### 压力测试实战
```bash
# 全方位压力测试套件
setup_performance_testing() {
    echo "=== 性能压测工具部署 ==="
    
    # 安装压测工具
    install_testing_tools() {
        # wrk - 现代HTTP压测工具
        if ! command -v wrk > /dev/null; then
            git clone https://github.com/wg/wrk.git /tmp/wrk
            cd /tmp/wrk && make && sudo cp wrk /usr/local/bin/
        fi
        
        # ab - Apache Bench
        yum install -y httpd-tools || apt-get install -y apache2-utils
        
        # hey - Go编写的压测工具
        wget -O /usr/local/bin/hey https://hey-release.s3.us-east-2.amazonaws.com/hey_linux_amd64
        chmod +x /usr/local/bin/hey
        
        echo "压测工具安装完成"
    }
    
    # 综合压测脚本
    cat > /usr/local/bin/web-benchmark.sh << 'EOF'
#!/bin/bash
# Web服务器综合压测脚本

TARGET_URL=${1:-"http://localhost"}
CONCURRENCY=${2:-100}
DURATION=${3:-60}
REPORT_DIR="/tmp/benchmark-$(date +%Y%m%d-%H%M%S)"

mkdir -p "$REPORT_DIR"

echo "🚀 开始压力测试"
echo "目标URL: $TARGET_URL"
echo "并发数: $CONCURRENCY"
echo "持续时间: ${DURATION}秒"
echo "报告目录: $REPORT_DIR"

# 预热测试
warmup_test() {
    echo "🔥 预热测试中..."
    curl -s "$TARGET_URL" > /dev/null
    ab -n 100 -c 10 "$TARGET_URL" > /dev/null 2>&1
    echo "预热完成"
}

# wrk压测
wrk_test() {
    echo "⚡ wrk压力测试..."
    
    wrk -t12 -c$CONCURRENCY -d${DURATION}s --latency "$TARGET_URL" > "$REPORT_DIR/wrk-report.txt"
    
    echo "wrk测试完成，结果保存到: $REPORT_DIR/wrk-report.txt"
    
    # 提取关键指标
    echo "📊 wrk测试结果摘要:"
    grep -E "(Requests/sec|Latency|Transfer/sec)" "$REPORT_DIR/wrk-report.txt"
}

# Apache Bench测试
ab_test() {
    echo "🔨 Apache Bench测试..."
    
    local total_requests=$((CONCURRENCY * DURATION))
    ab -n $total_requests -c $CONCURRENCY -g "$REPORT_DIR/ab-gnuplot.dat" "$TARGET_URL" > "$REPORT_DIR/ab-report.txt"
    
    echo "ab测试完成，结果保存到: $REPORT_DIR/ab-report.txt"
    
    # 提取关键指标
    echo "📊 ab测试结果摘要:"
    grep -E "(Requests per second|Time per request|Transfer rate)" "$REPORT_DIR/ab-report.txt"
}

# hey测试
hey_test() {
    echo "👋 hey压力测试..."
    
    hey -n $((CONCURRENCY * DURATION)) -c $CONCURRENCY -o csv "$TARGET_URL" > "$REPORT_DIR/hey-report.csv"
    
    echo "hey测试完成，结果保存到: $REPORT_DIR/hey-report.csv"
    
    # 处理CSV结果
    if command -v python3 > /dev/null; then
        python3 << PYTHON
import csv
import statistics

response_times = []
with open('$REPORT_DIR/hey-report.csv', 'r') as f:
    reader = csv.DictReader(f)
    for row in reader:
        if 'response-time' in row:
            response_times.append(float(row['response-time']))

if response_times:
    print(f"📊 hey测试结果摘要:")
    print(f"平均响应时间: {statistics.mean(response_times):.3f}s")
    print(f"中位数响应时间: {statistics.median(response_times):.3f}s")
    print(f"95%响应时间: {sorted(response_times)[int(len(response_times)*0.95)]:.3f}s")
PYTHON
    fi
}

# 系统监控
monitor_system() {
    echo "📱 系统监控启动..."
    
    # 监控脚本
    cat > "$REPORT_DIR/monitor.sh" << 'MONITOR'
#!/bin/bash
echo "timestamp,cpu_usage,memory_usage,load_avg,connections" > system-metrics.csv

for i in {1..60}; do
    timestamp=$(date '+%Y-%m-%d %H:%M:%S')
    cpu_usage=$(top -bn1 | grep "Cpu(s)" | awk '{print $2}' | sed 's/%us,//')
    memory_usage=$(free | grep Mem | awk '{printf "%.1f", $3/$2 * 100.0}')
    load_avg=$(uptime | awk -F'load average:' '{print $2}' | awk '{print $1}')
    connections=$(netstat -an | grep ESTABLISHED | wc -l)
    
    echo "$timestamp,$cpu_usage,$memory_usage,$load_avg,$connections" >> system-metrics.csv
    sleep 1
done
MONITOR
    
    chmod +x "$REPORT_DIR/monitor.sh"
    cd "$REPORT_DIR" && ./monitor.sh &
    MONITOR_PID=$!
}

# 生成综合报告
generate_report() {
    cat > "$REPORT_DIR/summary.md" << 'SUMMARY'
# Web服务器压力测试报告

## 测试概况
- 测试时间: $(date)
- 目标URL: $TARGET_URL
- 并发数: $CONCURRENCY
- 持续时间: ${DURATION}秒

## 测试工具对比

### wrk测试结果
```
$(cat wrk-report.txt | grep -A 20 "Running")
```

### Apache Bench测试结果
```
$(cat ab-report.txt | grep -A 10 "Server Software")
```

### 系统资源使用情况
最高CPU使用率: $(tail -n +2 system-metrics.csv | cut -d, -f2 | sort -n | tail -1)%
最高内存使用率: $(tail -n +2 system-metrics.csv | cut -d, -f3 | sort -n | tail -1)%
最高连接数: $(tail -n +2 system-metrics.csv | cut -d, -f5 | sort -n | tail -1)

## 性能建议
- 如果CPU使用率超过80%，考虑增加工作进程数
- 如果内存使用率超过85%，考虑优化缓存配置
- 如果连接数过高，检查keepalive设置
SUMMARY

    echo "📋 综合报告生成完成: $REPORT_DIR/summary.md"
}

# 执行测试流程
warmup_test
monitor_system

# 并发执行各种压测
wrk_test &
sleep 20
ab_test &
sleep 20
hey_test &

# 等待所有测试完成
wait

# 停止监控
if [[ -n "$MONITOR_PID" ]]; then
    kill $MONITOR_PID 2>/dev/null
fi

generate_report

echo "🎉 所有测试完成，报告目录: $REPORT_DIR"
EOF

    chmod +x /usr/local/bin/web-benchmark.sh
    
    install_testing_tools
    echo "性能压测工具部署完成"
}

# 缓存优化专项
optimize_caching_strategy() {
    echo "=== 缓存优化策略 ==="
    
    # Redis缓存配置
    setup_redis_cache() {
        cat > /etc/redis-cache.conf << 'EOF'
# Redis Web缓存优化配置
bind 127.0.0.1
port 6379
timeout 300
tcp-keepalive 60

# 内存优化
maxmemory 2gb
maxmemory-policy allkeys-lru
maxmemory-samples 5

# 持久化优化
save 900 1
save 300 10
save 60 10000

# 网络优化
tcp-backlog 511
timeout 0
tcp-keepalive 300

# 日志配置
loglevel notice
logfile /var/log/redis/redis-cache.log

# AOF配置
appendonly yes
appendfilename "appendonly.aof"
appendfsync everysec
EOF

        echo "Redis缓存配置完成"
    }
    
    # Nginx缓存优化
    optimize_nginx_cache() {
        cat > /etc/nginx/conf.d/cache-optimization.conf << 'EOF'
# Nginx缓存优化配置

# 代理缓存配置
proxy_cache_path /var/cache/nginx/proxy 
                 levels=1:2 
                 keys_zone=main_cache:100m 
                 inactive=60m 
                 max_size=10g 
                 use_temp_path=off;

# FastCGI缓存配置  
fastcgi_cache_path /var/cache/nginx/fastcgi 
                   levels=1:2 
                   keys_zone=php_cache:100m 
                   inactive=60m 
                   max_size=2g;

# 缓存服务器配置
server {
    listen 80;
    server_name cache.example.com;
    
    # 静态文件缓存
    location ~* \.(jpg|jpeg|png|gif|ico|svg|css|js|woff|woff2|ttf|eot|pdf)$ {
        expires 1y;
        add_header Cache-Control "public, no-transform";
        add_header Vary "Accept-Encoding";
        
        # 开启gzip
        gzip_static on;
        
        # 浏览器缓存
        if ($request_filename ~* ^.*?\.(eot|woff|woff2|ttf)$) {
            add_header Access-Control-Allow-Origin *;
        }
    }
    
    # API接口缓存
    location /api/ {
        # 缓存键设置
        proxy_cache main_cache;
        proxy_cache_key $scheme$proxy_host$request_uri$is_args$args;
        
        # 缓存时间
        proxy_cache_valid 200 302 10m;
        proxy_cache_valid 301 1h;
        proxy_cache_valid 404 1m;
        proxy_cache_valid any 5m;
        
        # 缓存控制
        proxy_cache_use_stale error timeout updating http_500 http_502 http_503 http_504;
        proxy_cache_lock on;
        proxy_cache_lock_timeout 5s;
        
        # 缓存头信息
        add_header X-Cache-Status $upstream_cache_status;
        add_header X-Cache-Key $scheme$proxy_host$request_uri$is_args$args;
        
        # 代理设置
        proxy_pass http://backend;
        proxy_set_header Host $host;
        proxy_set_header X-Real-IP $remote_addr;
        proxy_set_header X-Forwarded-For $proxy_add_x_forwarded_for;
    }
    
    # PHP缓存
    location ~ \.php$ {
        fastcgi_cache php_cache;
        fastcgi_cache_key $scheme$request_method$host$request_uri;
        fastcgi_cache_valid 200 301 302 10m;
        fastcgi_cache_valid 404 1m;
        
        # 缓存绕过条件
        fastcgi_cache_bypass $http_pragma $http_authorization $cookie_nocache $arg_nocache;
        fastcgi_no_cache $http_pragma $http_authorization $cookie_nocache $arg_nocache;
        
        add_header X-FastCGI-Cache $upstream_cache_status;
        
        fastcgi_pass unix:/var/run/php/php-fpm.sock;
        fastcgi_index index.php;
        include fastcgi_params;
    }
}

# 缓存清理位置
location ~ /purge(/.*) {
    allow 127.0.0.1;
    allow 192.168.1.0/24;
    deny all;
    
    proxy_cache_purge main_cache $scheme$proxy_host$1$is_args$args;
}
EOF

        echo "Nginx缓存优化配置完成"
    }
    
    # 缓存管理脚本
    cat > /usr/local/bin/cache-manager.sh << 'EOF'
#!/bin/bash
# 缓存管理脚本

NGINX_CACHE_DIR="/var/cache/nginx"
REDIS_CLI="redis-cli"

# 清理Nginx缓存
clean_nginx_cache() {
    echo "🧹 清理Nginx缓存..."
    
    if [[ -d "$NGINX_CACHE_DIR" ]]; then
        find "$NGINX_CACHE_DIR" -type f -delete
        echo "✅ Nginx缓存清理完成"
    else
        echo "❌ Nginx缓存目录不存在"
    fi
}

# 清理Redis缓存
clean_redis_cache() {
    local pattern=${1:-"*"}
    echo "🧹 清理Redis缓存 (模式: $pattern)..."
    
    if command -v redis-cli > /dev/null; then
        if [[ "$pattern" == "*" ]]; then
            $REDIS_CLI FLUSHDB
            echo "✅ Redis全部缓存清理完成"
        else
            keys=$($REDIS_CLI KEYS "$pattern")
            if [[ -n "$keys" ]]; then
                echo "$keys" | xargs $REDIS_CLI DEL
                echo "✅ Redis模式缓存清理完成"
            else
                echo "🔍 未找到匹配的Redis键"
            fi
        fi
    else
        echo "❌ Redis CLI不可用"
    fi
}

# 缓存统计
cache_stats() {
    echo "📊 缓存统计信息:"
    
    # Nginx缓存统计
    if [[ -d "$NGINX_CACHE_DIR" ]]; then
        nginx_files=$(find "$NGINX_CACHE_DIR" -type f | wc -l)
        nginx_size=$(du -sh "$NGINX_CACHE_DIR" 2>/dev/null | cut -f1)
        echo "📁 Nginx缓存: $nginx_files 个文件, 大小: $nginx_size"
    fi
    
    # Redis缓存统计
    if command -v redis-cli > /dev/null; then
        redis_keys=$($REDIS_CLI DBSIZE)
        redis_memory=$($REDIS_CLI INFO memory | grep used_memory_human | cut -d: -f2 | tr -d '\r')
        echo "🔑 Redis缓存: $redis_keys 个键, 内存: $redis_memory"
    fi
}

# 缓存预热
cache_warmup() {
    local url_list=${1:-"/etc/cache-warmup-urls.txt"}
    
    if [[ ! -f "$url_list" ]]; then
        echo "❌ URL列表文件不存在: $url_list"
        return 1
    fi
    
    echo "🔥 开始缓存预热..."
    
    while IFS= read -r url; do
        if [[ -n "$url" && ! "$url" =~ ^# ]]; then
            echo "预热: $url"
            curl -s "$url" > /dev/null
        fi
    done < "$url_list"
    
    echo "✅ 缓存预热完成"
}

# 主程序
case "$1" in
    "clean-nginx")
        clean_nginx_cache
        ;;
    "clean-redis")
        clean_redis_cache "$2"
        ;;
    "clean-all")
        clean_nginx_cache
        clean_redis_cache
        ;;
    "stats")
        cache_stats
        ;;
    "warmup")
        cache_warmup "$2"
        ;;
    *)
        echo "用法: $0 {clean-nginx|clean-redis [pattern]|clean-all|stats|warmup [url_list]}"
        echo "示例:"
        echo "  $0 clean-nginx          # 清理Nginx缓存"
        echo "  $0 clean-redis user:*   # 清理Redis用户相关缓存"
        echo "  $0 clean-all           # 清理所有缓存"
        echo "  $0 stats               # 显示缓存统计"
        echo "  $0 warmup urls.txt     # 缓存预热"
        exit 1
        ;;
esac
EOF

    chmod +x /usr/local/bin/cache-manager.sh
    
    setup_redis_cache
    optimize_nginx_cache
    echo "缓存优化策略部署完成"
}

# 执行安全加固
security_hardening() {
    echo "=== Web服务器安全加固 ==="
    
    # WAF规则配置
    setup_waf_rules() {
        cat > /etc/nginx/conf.d/security.conf << 'EOF'
# Web应用防火墙规则

# 基础安全头
add_header X-Frame-Options DENY always;
add_header X-Content-Type-Options nosniff always;
add_header X-XSS-Protection "1; mode=block" always;
add_header Referrer-Policy "strict-origin-when-cross-origin" always;
add_header Content-Security-Policy "default-src 'self'; script-src 'self' 'unsafe-inline' 'unsafe-eval'; style-src 'self' 'unsafe-inline';" always;

# 隐藏服务器信息
server_tokens off;
more_clear_headers Server;

# 限制请求方法
if ($request_method !~ ^(GET|HEAD|POST|PUT|DELETE|OPTIONS)$) {
    return 405;
}

# 阻止SQL注入
if ($args ~ "(\%27)|(\')|(drop|select|union|insert|update|delete|exec|script)" ) {
    return 403;
}

# 阻止XSS攻击
if ($args ~ "(<|%3C).*script.*(>|%3E)") {
    return 403;
}

# 阻止路径遍历
if ($args ~ "(\.\./)+") {
    return 403;
}

# 阻止恶意User-Agent
if ($http_user_agent ~* "(sqlmap|nikto|nmap|masscan|nessus|OpenVAS|w3af|Arachni|Burp|Metasploit)") {
    return 403;
}

# 限制文件上传
client_max_body_size 10m;
client_body_buffer_size 128k;

# 超时设置
client_header_timeout 10s;
client_body_timeout 10s;
send_timeout 10s;

# 限制并发连接
limit_conn_zone $binary_remote_addr zone=conn_limit_per_ip:10m;
limit_conn conn_limit_per_ip 20;

# 限制请求频率
limit_req_zone $binary_remote_addr zone=req_limit_per_ip:10m rate=10r/s;
limit_req zone=req_limit_per_ip burst=20 nodelay;

# 地理位置封锁（需要GeoIP模块）
# geoip_country /usr/share/GeoIP/GeoIP.dat;
# map $geoip_country_code $allowed_country {
#     default yes;
#     CN no;
#     RU no;
#     KP no;
# }
# 
# if ($allowed_country = no) {
#     return 403;
# }
EOF

        echo "WAF规则配置完成"
    }
    
    # 入侵检测系统
    setup_ids() {
        cat > /usr/local/bin/web-ids.py << 'EOF'
#!/usr/bin/env python3
import re
import time
import json
from collections import defaultdict, deque
from datetime import datetime, timedelta

class WebIDS:
    def __init__(self):
        self.attack_patterns = {
            'sql_injection': [
                r"(\%27)|(\')|(drop|select|union|insert|update|delete|exec|script)",
                r"(1=1|1=1--|1=1#|1=1/*)",
                r"(or|and)\s+\d+\s*=\s*\d+",
            ],
            'xss': [
                r"(<|%3C).*script.*(>|%3E)",
                r"javascript:",
                r"vbscript:",
                r"onload|onerror|onclick",
            ],
            'path_traversal': [
                r"(\.\./)+",
                r"\\\\",
                r"/etc/passwd",
                r"/proc/",
            ],
            'command_injection': [
                r";\s*(ls|ps|cat|rm|wget|curl)",
                r"\|\s*(ls|ps|cat|rm|wget|curl)",
                r"&&\s*(ls|ps|cat|rm|wget|curl)",
            ]
        }
        
        self.ip_requests = defaultdict(lambda: deque(maxlen=100))
        self.blocked_ips = set()
        self.attack_counts = defaultdict(int)
    
    def analyze_log_line(self, log_line):
        """分析单行日志"""
        # 简化的日志解析（实际需要根据日志格式调整）
        match = re.match(
            r'(\S+) - - \[([^\]]+)\] "([^"]*)" (\d+) (\d+) "([^"]*)" "([^"]*)"',
            log_line
        )
        
        if not match:
            return None
        
        ip, timestamp, request, status, size, referer, user_agent = match.groups()
        
        return {
            'ip': ip,
            'timestamp': timestamp,
            'request': request,
            'status': int(status),
            'size': int(size),
            'referer': referer,
            'user_agent': user_agent
        }
    
    def detect_attacks(self, log_entry):
        """检测攻击模式"""
        attacks = []
        request = log_entry.get('request', '')
        user_agent = log_entry.get('user_agent', '')
        
        # 检查各种攻击模式
        for attack_type, patterns in self.attack_patterns.items():
            for pattern in patterns:
                if re.search(pattern, request, re.IGNORECASE) or \
                   re.search(pattern, user_agent, re.IGNORECASE):
                    attacks.append(attack_type)
                    break
        
        return attacks
    
    def detect_brute_force(self, log_entry):
        """检测暴力破解"""
        ip = log_entry['ip']
        status = log_entry['status']
        timestamp = datetime.now()
        
        # 记录请求时间
        self.ip_requests[ip].append(timestamp)
        
        # 检查5分钟内的失败请求
        recent_requests = [
            t for t in self.ip_requests[ip] 
            if timestamp - t <= timedelta(minutes=5)
        ]
        
        failed_requests = [
            t for t in recent_requests 
            if status in [401, 403, 404]
        ]
        
        # 如果5分钟内失败请求超过20次，认为是暴力破解
        if len(failed_requests) > 20:
            return True
        
        return False
    
    def process_log_file(self, log_file):
        """处理日志文件"""
        try:
            with open(log_file, 'r') as f:
                for line in f:
                    log_entry = self.analyze_log_line(line.strip())
                    if not log_entry:
                        continue
                    
                    ip = log_entry['ip']
                    
                    # 检测攻击
                    attacks = self.detect_attacks(log_entry)
                    if attacks:
                        print(f"🚨 检测到攻击 from {ip}: {', '.join(attacks)}")
                        print(f"   请求: {log_entry['request']}")
                        self.attack_counts[ip] += len(attacks)
                    
                    # 检测暴力破解
                    if self.detect_brute_force(log_entry):
                        print(f"🔨 检测到暴力破解 from {ip}")
                        self.blocked_ips.add(ip)
                    
                    # 自动封锁恶意IP
                    if self.attack_counts[ip] > 5:
                        self.blocked_ips.add(ip)
                        print(f"🚫 IP {ip} 已被自动封锁")
        
        except Exception as e:
            print(f"处理日志文件出错: {e}")
    
    def generate_report(self):
        """生成安全报告"""
        report = {
            'timestamp': datetime.now().isoformat(),
            'total_attacks': sum(self.attack_counts.values()),
            'blocked_ips': list(self.blocked_ips),
            'top_attackers': sorted(
                self.attack_counts.items(), 
                key=lambda x: x[1], 
                reverse=True
            )[:10]
        }
        
        return report

if __name__ == "__main__":
    import sys
    
    if len(sys.argv) != 2:
        print("用法: python3 web-ids.py <log_file>")
        sys.exit(1)
    
    ids = WebIDS()
    ids.process_log_file(sys.argv[1])
    
    report = ids.generate_report()
    print("\n📋 安全分析报告:")
    print(f"总攻击次数: {report['total_attacks']}")
    print(f"封锁IP数量: {len(report['blocked_ips'])}")
    
    if report['top_attackers']:
        print("\n🔝 攻击者排行:")
        for ip, count in report['top_attackers']:
            print(f"  {ip}: {count}次攻击")
EOF

        chmod +x /usr/local/bin/web-ids.py
        echo "入侵检测系统配置完成"
    }
    
    # SSL/TLS安全配置
    setup_ssl_security() {
        cat > /etc/nginx/conf.d/ssl-security.conf << 'EOF'
# SSL/TLS安全配置

# 现代SSL配置
ssl_protocols TLSv1.2 TLSv1.3;
ssl_ciphers ECDHE-ECDSA-AES128-GCM-SHA256:ECDHE-RSA-AES128-GCM-SHA256:ECDHE-ECDSA-AES256-GCM-SHA384:ECDHE-RSA-AES256-GCM-SHA384:ECDHE-ECDSA-CHACHA20-POLY1305:ECDHE-RSA-CHACHA20-POLY1305:DHE-RSA-AES128-GCM-SHA256:DHE-RSA-AES256-GCM-SHA384;
ssl_prefer_server_ciphers off;

# SSL会话缓存
ssl_session_cache shared:SSL:50m;
ssl_session_timeout 1d;
ssl_session_tickets off;

# OCSP装订
ssl_stapling on;
ssl_stapling_verify on;
resolver 8.8.8.8 8.8.4.4 valid=300s;
resolver_timeout 5s;

# 安全头
add_header Strict-Transport-Security "max-age=63072000; includeSubDomains; preload" always;
add_header X-Frame-Options DENY always;
add_header X-Content-Type-Options nosniff always;

# DH参数（需要预先生成）
# ssl_dhparam /etc/ssl/certs/dhparam.pem;
EOF

        # 生成DH参数
        if [[ ! -f /etc/ssl/certs/dhparam.pem ]]; then
            echo "🔐 生成DH参数（这可能需要几分钟）..."
            openssl dhparam -out /etc/ssl/certs/dhparam.pem 2048
        fi
        
        echo "SSL/TLS安全配置完成"
    }
    
    setup_waf_rules
    setup_ids
    setup_ssl_security
}

# 执行安全加固
security_hardening
echo "Web服务器安全加固完成"
```

这门手艺说到底，就是个"稳"字。服务器跟人一样，平时保养好了，关键时刻才不掉链子。监控要到位，故障要能自愈，安全防护得跟上。掌握了这些套路，Web服务器这活儿就算是拿下了！
