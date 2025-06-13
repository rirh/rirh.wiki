# 初始化设置VPS

### DD Debian12

```bash
bash <(curl -s https://raw.githubusercontent.com/bin456789/reinstall/main/reinstall.sh || wget -qO - $_) debian 12
# 一键DD Debian，系统干净利索
```

```sh
#  一键DD Debian
# 10.140.0.6  谷歌云VPS内网IP 谷歌云后台去找
# 10.140.0.1  谷歌云VPS内网IP的网关 前三位数和IP相同 第四位数为1
# -p 密码
bash <(wget --no-check-certificate -qO- 'https://raw.githubusercontent.com/MoeClub/Note/master/InstallNET.sh') --ip-addr 10.140.0.6 --ip-gate 10.140.0.1 --ip-mask 255.255.255.0 -d 11 -v 64 -p Q7DYU07o4oK21H40/YLXRA== -port 22 
```

### 测评脚本

```sh
curl -L https://raw.githubusercontent.com/oneclickvirt/ecs/master/goecs.sh -o goecs.sh && chmod +x goecs.sh && bash goecs.sh env && bash goecs.sh install && goecs
```

### SSH 公钥配置

```bash
# 下面几行抄过去就成
apt update && apt install git unzip wget curl sudo -y
mkdir -p ~/.ssh && chmod 700 ~/.ssh
echo 'ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIJAGDmWcbssk5mCEbAyljKDjuHlnoogUWiCLJGvX8BGL only_tierhu@163.com' | sudo tee -a ~/.ssh/authorized_keys
chmod 600 ~/.ssh/authorized_keys

sudo sed -i 's/^#\?PermitRootLogin.*/PermitRootLogin yes/g' /etc/ssh/sshd_config
sudo sed -i 's/^#\?PubkeyAuthentication.*/PubkeyAuthentication yes/g' /etc/ssh/sshd_config
sudo sed -i 's/^#\?PasswordAuthentication.*/PasswordAuthentication no/g' /etc/ssh/sshd_config
sudo sed -i 's/^#\?ChallengeResponseAuthentication.*/ChallengeResponseAuthentication no/g' /etc/ssh/sshd_config
sudo sed -i 's/^#\?UsePAM.*/UsePAM no/g' /etc/ssh/sshd_config
sudo systemctl restart ssh
# 以后只能用密钥，安全！
```

---

## 系统优化、端口开放、加速算法

```bash
apt install curl sudo iptables -y
sudo modprobe tcp_bbr
sudo sysctl -w net.core.default_qdisc=fq
sudo sysctl -w net.ipv4.tcp_congestion_control=bbr
lsmod | grep bbr
# BBR启用，网速快一截
sudo apt install -y iptables-persistent
sudo iptables -I INPUT -p tcp -m multiport --dports 22,80,443,27382,27383,27384,2379,2380 -j ACCEPT
sudo netfilter-persistent save
sudo netfilter-persistent reload
# 端口全开，服务能通外头
```

---

## 重点：sing-box 代理，证书一条龙

```bash
bash <(curl -fsSL https://sing-box.app/deb-install.sh)
mkdir -p /etc/hysteria && openssl ecparam -genkey -name prime256v1 -out /etc/hysteria/private.key && openssl req -new -x509 -days 3650 -key /etc/hysteria/private.key -out /etc/hysteria/cert.pem -subj "/CN=bing.com"

# 下面配置直接用，参数要会换
sudo tee /etc/sing-box/config.json >/dev/null <<'EOF'
{
    "inbounds": [
        {
            "type": "hysteria2",
            "listen": "::",
            "listen_port": 27382,
            "users": [{"password": "Dvk8lnM2JMdHdew1w48CyA=="}],
            "masquerade": "https://bing.com",
            "tls": {"enabled": true,"alpn":["h3"],"certificate_path": "/etc/hysteria/cert.pem","key_path": "/etc/hysteria/private.key"}
        },
        {
            "type": "vless",
            "listen": "::",
            "listen_port": 27383,
            "users": [{"uuid": "5C31C078-7985-45F1-AA66-472AF4548F08","flow": "xtls-rprx-vision"}],
            "tls": {"enabled": true,"server_name": "www.tesla.com","reality": {"enabled": true,"handshake": {"server": "www.tesla.com","server_port": 443},"private_key": "COydMNH1AiN4dJCH8BTMu9JjLD_galgM_lrFNQJ3QXk","short_id": ["fdb56895c19550c6"]}}
        },
        {
            "type": "socks",
            "tag": "socks-in",
            "listen": "0.0.0.0",
            "listen_port": 27384,
            "users": [{"username": "sock5","password": "fdb56895c19550c6"}]
        }
    ],
    "outbounds": [{"type": "direct"}]
}
EOF

sudo systemctl restart sing-box
# 密码私钥记得自己换！别全网抄
```

---

## Nginx+Certbot，HTTPS 不求人

```bash
sudo apt install nginx -y
echo 'server {listen 80;server_name tigerzh.com;return 301 https://$host$request_uri;}' | sudo tee /etc/nginx/conf.d/tigerzh.com.conf
sudo systemctl restart nginx
sudo snap install --classic certbot
sudo ln -s /snap/bin/certbot /usr/bin/certbot
sudo certbot --nginx
# SSL 证书自动签，全程不用操心
```

---

## 总结

一行一条命令，照抄直接用。能用密钥登，能跑代理，能连数据库，能上 SSL。  
配置全自动，少打字多喝茶，不会还真说不过去。  
有问题，先看日志；真不行，留言问我。  