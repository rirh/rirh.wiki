嘿，大家好！👋 今天咱们来聊聊怎么用一行脚本搞定 VPS 环境配置，简直就是服务器小白的福音。你是不是也曾在服务器配置面前感到无从下手？别担心，今天的干货会让你一秒变成操作达人！🤓✨

#### 🛠️ 脚本概述

在这篇博客中，我们将用一行脚本完成一系列服务器配置步骤，从设置 SSH 公钥到安装服务，再到配置 Nginx 和 Certbot，通通搞定。💪💻

**目标**：
1. 添加 SSH 公钥并重启 SSH 服务。
2. 更新系统并安装必要的软件。
3. 配置防火墙，开放必要的端口。
4. 设置时区，优化日志管理。
5. 安装和配置 `sing-box`、Redis、PostgreSQL。
6. 配置 Nginx 实现 HTTPS 重定向，并用 Certbot 申请 SSL 证书。

#### 🎯 脚本解析

机器测评 

```bash
curl -L https://raw.githubusercontent.com/oneclickvirt/ecs/master/goecs.sh -o goecs.sh && chmod +x goecs.sh && bash goecs.sh env && bash goecs.sh install && goecs

```
一键DD Debian
```bash
#  一键DD Debian
bash <(curl -s https://raw.githubusercontent.com/bin456789/reinstall/main/reinstall.sh || wget -qO - $_) debian 12
```
Google云一键DD Debian
```bash
#  一键DD Debian
bash <(wget --no-check-certificate -qO- 'https://raw.githubusercontent.com/MoeClub/Note/master/InstallNET.sh') --ip-addr 10.140.0.6 --ip-gate 10.140.0.1 --ip-mask 255.255.255.0 -d 11 -v 64 -p Q7DYU07o4oK21H40/YLXRA== -port 22 
```

```sh
# 关闭密码登录开启sshkey登录
##### 开启PermitRootLogin参数 并重启sshd
apt update && apt install git unzip wget curl sudo -y
mkdir -p ~/.ssh
chmod 700 ~/.ssh

# 配置 SSH 服务器
sudo sed -i 's/^#\?PermitRootLogin.*/PermitRootLogin yes/g' /etc/ssh/sshd_config
# 启用密钥认证
sudo sed -i 's/^#\?PubkeyAuthentication.*/PubkeyAuthentication yes/g' /etc/ssh/sshd_config
# 禁用密码认证
sudo sed -i 's/^#\?PasswordAuthentication.*/PasswordAuthentication no/g' /etc/ssh/sshd_config
sudo sed -i 's/^#\?ChallengeResponseAuthentication.*/ChallengeResponseAuthentication no/g' /etc/ssh/sshd_config
sudo sed -i 's/^#\?UsePAM.*/UsePAM no/g' /etc/ssh/sshd_config

# 添加公钥
echo 'ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIJAGDmWcbssk5mCEbAyljKDjuHlnoogUWiCLJGvX8BGL only_tierhu@163.com' | sudo tee -a ~/.ssh/authorized_keys

# 确保 authorized_keys 权限正确
chmod 600 ~/.ssh/authorized_keys

# 重启 SSH 服务
sudo systemctl restart ssh
```
一键初始化sing-box
```bash
bash <(curl -s https://gist.githubusercontent.com/rirh/5b49951112a45c04eaff598ddc92b428/raw/b47fbc1d028936de283804459acbf9c220eca7a3/reset.sh)
```

让我们一起看一下这个神奇的脚本是如何将这些任务一一完成的：

```bash
私钥：COydMNH1AiN4dJCH8BTMu9JjLD_galgM_lrFNQJ3QXk
公钥：1wyaxRcYc0Y2IUFRqVXyFiUQXTy1kCvU86SNd2O7cF8
```
代理版本
```bash
#!/bin/bash

# 错误处理函数
error_exit() {
    echo "$1" 1>&2
    exit 1
}
apt install curl sudo iptables -y
# 启用bbr加速算法
sudo modprobe tcp_bbr
sudo sysctl -w net.core.default_qdisc=fq
sudo sysctl -w net.ipv4.tcp_congestion_control=bbr
lsmod | grep bbr
# 开放端口
sudo iptables -I INPUT -p tcp --dport 80 -j ACCEPT
sudo iptables -I INPUT -p tcp --dport 443 -j ACCEPT
sudo iptables -I INPUT -p tcp --dport 27382 -j ACCEPT
sudo iptables -I INPUT -p tcp --dport 27383 -j ACCEPT
sudo iptables -I INPUT -p tcp --dport 27384 -j ACCEPT
sudo iptables-save || error_exit "Failed to save iptables configuration."

# 设置默认时间区间
sudo timedatectl set-timezone Asia/Shanghai || error_exit "Failed to set timezone."

# 日志修改
sudo sed -i 's/^#SystemMaxUse=.*/SystemMaxUse=500M/' /etc/systemd/journald.conf
sudo systemctl restart systemd-journald || error_exit "Failed to restart systemd-journald."

# 安装 sing-box
bash <(curl -fsSL https://sing-box.app/deb-install.sh) || error_exit "Failed to install sing-box."
# 配置证书
mkdir -p /etc/hysteria && openssl ecparam -genkey -name prime256v1 -out /etc/hysteria/private.key && openssl req -new -x509 -days 3650 -key /etc/hysteria/private.key -out /etc/hysteria/cert.pem -subj "/CN=bing.com"

# 配置 sing-box
sudo sh -c 'cat > /etc/sing-box/config.json <<EOF
{
    "inbounds": [
        {
            "type": "hysteria2",
            "listen": "::",
            "listen_port": 27382,
            "users": [
                {
                    "password": "Dvk8lnM2JMdHdew1w48CyA=="
                }
            ],
            "masquerade": "https://bing.com",
            "tls": {
                "enabled": true,
                "alpn": [
                    "h3"
                ],
                "certificate_path": "/etc/hysteria/cert.pem",
                "key_path": "/etc/hysteria/private.key"
            }
        },
        {
            "type": "vless",
            "listen": "::",
            "listen_port": 27383,
            "users": [
                {
                    "uuid": "5C31C078-7985-45F1-AA66-472AF4548F08",
                    "flow": "xtls-rprx-vision"
                }
            ],
            "tls": {
                "enabled": true,
                "server_name": "www.tesla.com",
                "reality": {
                    "enabled": true,
                    "handshake": {
                        "server": "www.tesla.com",
                        "server_port": 443
                    },
                    "private_key": "COydMNH1AiN4dJCH8BTMu9JjLD_galgM_lrFNQJ3QXk",
                    "short_id": [
                        "fdb56895c19550c6"
                    ]
                }
            }
        },
        {
            "type": "socks",
            "tag": "socks-in",
            "listen": "0.0.0.0",
            "listen_port": 27384,
            "users": [
                {
                    "username": "sock5",
                    "password": "fdb56895c19550c6"
                }
            ]
        }
    ],
    "outbounds": [
        {
            "type": "direct"
        }
    ]
}
EOF'
sudo systemctl restart sing-box || error_exit "Failed to restart sing-box."

echo "Script executed successfully."
```

完整版
```bash
#!/bin/bash

# 错误处理函数
error_exit() {
    echo "$1" 1>&2
    exit 1
}
apt install curl sudo iptables -y
# 设置公钥
##### 开启PermitRootLogin参数 并重启sshd
mkdir -p ~/.ssh
chmod 700 ~/.ssh

# 配置 SSH 服务器
sudo sed -i 's/^#\?PermitRootLogin.*/PermitRootLogin yes/g' /etc/ssh/sshd_config
# 启用密钥认证
sudo sed -i 's/^#\?PubkeyAuthentication.*/PubkeyAuthentication yes/g' /etc/ssh/sshd_config
# 禁用密码认证
sudo sed -i 's/^#\?PasswordAuthentication.*/PasswordAuthentication no/g' /etc/ssh/sshd_config
sudo sed -i 's/^#\?ChallengeResponseAuthentication.*/ChallengeResponseAuthentication no/g' /etc/ssh/sshd_config
sudo sed -i 's/^#\?UsePAM.*/UsePAM no/g' /etc/ssh/sshd_config

# 添加公钥
echo 'ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIJAGDmWcbssk5mCEbAyljKDjuHlnoogUWiCLJGvX8BGL only_tierhu@163.com' | sudo tee -a ~/.ssh/authorized_keys

# 确保 authorized_keys 权限正确
chmod 600 ~/.ssh/authorized_keys

# 重启 SSH 服务
sudo systemctl restart ssh
# 启用bbr加速算法
sudo modprobe tcp_bbr
sudo sysctl -w net.core.default_qdisc=fq
sudo sysctl -w net.ipv4.tcp_congestion_control=bbr
lsmod | grep bbr
# 更新系统
sudo apt update && sudo apt upgrade -y || error_exit "Failed to update and upgrade system."

# 开放端口
sudo iptables -I INPUT -p tcp --dport 80 -j ACCEPT
sudo iptables -I INPUT -p tcp --dport 443 -j ACCEPT
sudo iptables -I INPUT -p tcp --dport 27382 -j ACCEPT
sudo iptables -I INPUT -p tcp --dport 27383 -j ACCEPT
sudo iptables -I INPUT -p tcp --dport 27384 -j ACCEPT
sudo iptables-save || error_exit "Failed to save iptables configuration."

# 设置默认时间区间
sudo timedatectl set-timezone Asia/Shanghai || error_exit "Failed to set timezone."

# 日志修改
sudo sed -i 's/^#SystemMaxUse=.*/SystemMaxUse=500M/' /etc/systemd/journald.conf
sudo systemctl restart systemd-journald || error_exit "Failed to restart systemd-journald."

# 安装 sing-box
bash <(curl -fsSL https://sing-box.app/deb-install.sh) || error_exit "Failed to install sing-box."
# 配置证书
mkdir -p /etc/hysteria && openssl ecparam -genkey -name prime256v1 -out /etc/hysteria/private.key && openssl req -new -x509 -days 3650 -key /etc/hysteria/private.key -out /etc/hysteria/cert.pem -subj "/CN=bing.com"

# 配置 sing-box
sudo sh -c 'cat > /etc/sing-box/config.json <<EOF
{
    "inbounds": [
        {
            "type": "hysteria2",
            "listen": "::",
            "listen_port": 27382,
            "users": [
                {
                    "password": "Dvk8lnM2JMdHdew1w48CyA=="
                }
            ],
            "masquerade": "https://bing.com",
            "tls": {
                "enabled": true,
                "alpn": [
                    "h3"
                ],
                "certificate_path": "/etc/hysteria/cert.pem",
                "key_path": "/etc/hysteria/private.key"
            }
        },
        {
            "type": "vless",
            "listen": "::",
            "listen_port": 27383,
            "users": [
                {
                    "uuid": "5C31C078-7985-45F1-AA66-472AF4548F08",
                    "flow": "xtls-rprx-vision"
                }
            ],
            "tls": {
                "enabled": true,
                "server_name": "www.tesla.com",
                "reality": {
                    "enabled": true,
                    "handshake": {
                        "server": "www.tesla.com",
                        "server_port": 443
                    },
                    "private_key": "COydMNH1AiN4dJCH8BTMu9JjLD_galgM_lrFNQJ3QXk",
                    "short_id": [
                        "fdb56895c19550c6"
                    ]
                }
            }
        },
        {
            "type": "socks",
            "tag": "socks-in",
            "listen": "0.0.0.0",
            "listen_port": 27384,
            "users": [
                {
                    "username": "sock5",
                    "password": "fdb56895c19550c6"
                }
            ]
        }
    ],
    "outbounds": [
        {
            "type": "direct"
        }
    ]
}
EOF'
sudo systemctl restart sing-box || error_exit "Failed to restart sing-box."


# 安装 Redis 并配置密码
PASSWORD="GUmWxnsgbwQXgHF5X2rPBg=="
sudo apt install redis-server -y || error_exit "Failed to install Redis."
sudo sed -i "s/^requirepass .*/requirepass $PASSWORD/" /etc/redis/redis.conf
sudo systemctl start redis-server
sudo systemctl enable redis-server || error_exit "Failed to start and enable Redis server."

# 安装并配置 PostgreSQL
sudo apt install postgresql postgresql-contrib -y || error_exit "Failed to install PostgreSQL."
sudo sh -c "echo 'host    all             all             0.0.0.0/0            md5' >> /etc/postgresql/14/main/pg_hba.conf"
sudo systemctl start postgresql
sudo systemctl enable postgresql || error_exit "Failed to start and enable PostgreSQL."
# 设置 PostgreSQL 默认账号密码
sudo -u postgres psql -c "CREATE DATABASE voh;" || error_exit "Failed to create PostgreSQL database."
sudo -u postgres psql -c "CREATE USER voh WITH PASSWORD '$PASSWORD';" || error_exit "Failed to create PostgreSQL user."
sudo -u postgres psql -c "GRANT ALL PRIVILEGES ON DATABASE voh TO voh;" || error_exit "Failed to grant privileges to PostgreSQL user."

# 安装 Nginx 并配置 HTTPS 重定向
sudo apt install nginx -y || error_exit "Failed to install Nginx."
echo 'server {
    listen 80;
    server_name tigerzh.com;
    return 301 https://$host$request_uri;
}' | sudo tee /etc/nginx/conf.d/tigerzh.com.conf > /dev/null
sudo systemctl restart nginx || error_exit "Failed to restart Nginx."

# 安装并配置 Certbot
sudo snap install --classic certbot || error_exit "Failed to install Certbot."
sudo ln -s /snap/bin/certbot /usr/bin/certbot
sudo certbot --nginx || error_exit "Failed to obtain SSL certificate with Certbot."

echo "Script executed successfully."
```

#### 🚀 脚本亮点

1. **SSH 公钥设置**：用一行代码搞定 SSH 公钥配置，让你轻松安全地访问 VPS。🔑
2. **系统更新**：一键更新系统，确保你的服务器拥有最新的安全补丁和功能。🔄
3. **防火墙配置**：开放必要端口，保证你的服务能够正常对外提供服务。🔓
4. **时区设置**：调整到中国时区，让时间戳更加符合本地时间。🕰️
5. **日志管理**：优化系统日志设置，防止日志文件过大影响系统性能。📝
6. **服务安装与配置**：
   - **`sing-box`**：搭建你的代理服务，提升网络体验。🌐
   - **Redis**：安装并配置内存数据库，支持高效的数据缓存。⚡
   - **PostgreSQL**：配置数据库，存储重要数据。🗄️
7. **Nginx 配置**：实现 HTTP 到 HTTPS 的自动重定向，为你的站点提供安全保障。🔒
8. **Certbot 申请 SSL 证书**：免费申请 SSL 证书，确保网站安全。🛡️

#### 总结

这段脚本不仅能帮你完成基础的 VPS 配置，还能让你快速上手复杂的服务安装与配置。🌟 现在你只需运行这段脚本，就能在最短时间内完成服务器的搭建和安全设置。🛠️🚀 

如果你觉得这个脚本有用，不妨收藏起来备用。希望这个小技巧能帮到你，让你的服务器管理更轻松！😄✨

如有疑问或建议，欢迎留言讨论哦~ 💬👨‍💻