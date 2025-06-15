# K3s 高可用集群部署指南（适用于小内存、跨地域环境）

本指南适用于内存资源较小但需要高可用的 K3s 集群场景，适合部署在跨地域、跨云、无内网直连的环境中。结合 [Netmaker](https://www.netmaker.io/) 实现虚拟内网组网，保障多节点间安全、稳定通信。

## 一、初始化准备工作

### 1. 安装必要工具

```bash
sudo apt-get update
sudo apt-get install -y open-iscsi telnet dnsutils git  netcat-openbsd iproute2
```

### 2. 日志优化（适合小内存节点）

编辑 `/etc/systemd/journald.conf`，优化日志占用：

```ini
[Journal]
Storage=persistent
SystemMaxUse=2G
Compress=yes
MaxRetentionSec=7d
MaxLevelStore=info
```

重启生效：

```bash
sudo systemctl restart systemd-journald
```

### 3. 启用内核转发功能

编辑 `vi /etc/sysctl.conf`，确保以下配置：

```conf
# vi /etc/sysctl.conf
net.bridge.bridge-nf-call-iptables=1  # 可选，某些内核不支持
net.ipv4.ip_forward=1
```

使配置生效：

```bash
sudo modprobe br_netfilter
sudo sysctl -p
```

### 4. 防火墙设置（推荐使用 Netmaker 时手动开放）

安装防火墙规则持久化工具：

```bash
sudo apt install -y iptables-persistent
```

添加常用端口规则：

```bash
# sudo iptables -L -n -v 查看所有规则
sudo iptables -I INPUT -p tcp -m multiport --dports 22,80,443,6443,27382,27383,27384,2379,2380,10250 -j ACCEPT
sudo iptables -I INPUT -p udp --dport 8472 -j ACCEPT         # VXLAN
sudo iptables -I INPUT -p udp --dport 51821 -j ACCEPT         # Netmaker WireGuard
sudo iptables -I INPUT -p tcp --dport 8081 -j ACCEPT          # Netmaker gRPC
sudo iptables -I INPUT -p tcp --dport 1883 -j ACCEPT          # Netmaker MQTT
```

保存规则并重载：

```bash
sudo netfilter-persistent save
sudo netfilter-persistent reload
```

> 你也可以直接使用如下 `iptables` 模板：

```iptables
*filter
:INPUT DROP [0:0]
:FORWARD ACCEPT [0:0]
:OUTPUT ACCEPT [0:0]

-A INPUT -i lo -j ACCEPT
-A INPUT -m conntrack --ctstate ESTABLISHED,RELATED -j ACCEPT
-A INPUT -p tcp -m multiport --dports 22,80,443,6443,27382,27383,27384,2379,2380,10250 -j ACCEPT
-A INPUT -p udp --dport 8472 -j ACCEPT
-A INPUT -p udp --dport 51821 -j ACCEPT
-A INPUT -p tcp --dport 8081 -j ACCEPT
-A INPUT -p icmp -j ACCEPT

COMMIT
```

### 5. 主机名与 `/etc/hosts` 设置

修改主机名（推荐命名规范：角色-地域-末段IP）：

```bash
sudo hostnamectl set-hostname node-hk-242
```

编辑 `/etc/hosts` 文件，确保如下内容：

```conf
127.0.0.1        localhost
127.0.0.1        node-hk-242

# The following lines are desirable for IPv6 capable hosts
::1              localhost ip6-localhost ip6-loopback
ff02::1          ip6-allnodes
ff02::2          ip6-allrouters
# sudo systemctl restart systemd-hostnamed
```


### 6. 时间同步配置

启用系统时间同步：

```bash
sudo timedatectl set-ntp true
```

如未安装服务：

```bash
sudo apt install -y systemd-timesyncd
sudo systemctl enable --now systemd-timesyncd
```

------

## 二、部署 K3s 高可用集群

> 所有节点使用 Netmaker 分配的虚拟 IP 通信（如 `100.0.0.x`）。**避免使用公网 IP 暴露内核 API！**

### 1. 初始化第一个 Server 节点

```sh
# ha 高可用模式启动 内部使用sqlite 或者 etcd数据库 
curl -sfL https://get.k3s.io | sh -s - server \
    --cluster-init \
    --node-ip=100.0.0.1 \
    --advertise-address=100.0.0.1 \
    --tls-san=k3s.yesheng.de
    --disable=traefik
# 第一次创建集群
curl -sfL https://get.k3s.io | sh -s - server \
    --cluster-init \
    --tls-san=k3s.yesheng.de
    --disable=traefik
# 建立完成netmaker网络后 
curl -sfL https://get.k3s.io | sh -s - server \
    --node-ip=100.0.0.1 \
    --advertise-address=100.0.0.1 \
    --tls-san=k3s.yesheng.de \
    --disable=traefik \
    --flannel-iface=netmaker 

    
```

### 2. 安装 NGINX Ingress Controller

安装 NGINX Ingress Controller 替代默认的 Traefik：

```bash
# 添加 Helm 仓库
helm repo add ingress-nginx https://kubernetes.github.io/ingress-nginx
helm repo update

# 安装 NGINX Ingress Controller
helm install ingress-nginx ingress-nginx/ingress-nginx \
  --namespace ingress-nginx --create-namespace \
  --set controller.hostNetwork=true \
  --set controller.dnsPolicy=ClusterFirstWithHostNet \
  --set controller.kind=DaemonSet \
  --set controller.service.type="ClusterIP"
```

验证安装：

```bash
kubectl get pods -n ingress-nginx
kubectl get ingressclass
```

### 3. 部署 Netmaker **内网平台**

部署 Netmaker：

```bash
kubectl apply -f netmaker.yml
```

> 确保每个节点之间 `ping 100.0.0.x` 通畅。如不通可尝试重新拉取配置：

```bash
sudo netclient pull

netclient uninstall &&  wget -O netclient https://fileserver.netmaker.io/releases/download/v0.90.0/netclient-linux-arm64 && sudo chmod +x ./netclient && sudo ./netclient install && sudo netclient join -t eyJzZXJ2ZXIiOiJubS55ZXNoZW5nLmRlL2FwaSIsInZhbHVlIjoiQlhRRUtFQ0hNV1haV1hEWUhXWFhKRDdVMlQ3SUZaRkYifQ==

wget -O netclient https://fileserver.netmaker.io/releases/download/v0.99.0/netclient-linux-amd64 && sudo chmod +x ./netclient && sudo ./netclient install && sudo netclient join -t eyJzZXJ2ZXIiOiJubS55ZXNoZW5nLmRlL2FwaSIsInZhbHVlIjoiQlhRRUtFQ0hNV1haV1hEWUhXWFhKRDdVMlQ3SUZaRkYifQ==
```

### 4. 部署prometheus-community监控平台 

```sh
kubectl apply -f prometheus.yml 
helm upgrade --install monitoring prometheus-community/kube-prometheus-stack \
   -n monitoring --create-namespace \
   -f prometheus-values.yaml
```

### 5. 获取集群加入 Token

```bash
cat /var/lib/rancher/k3s/server/token
```

示例输出：

```
K100f9f17d4f6baf5a9c6e629f32ec434f6dea8be153fa9f686610c5f50ff865d7a::server:bb075722853859bf0d476729b8e03888
```

### 6. 添加 Server 节点

```bash
K3S_TOKEN="<上述 token>"
curl -sfL https://get.k3s.io | K3S_TOKEN=$K3S_TOKEN sh -s - server \
    --server https://100.0.0.1:6443 \
    --node-ip=100.0.0.2 \
    --advertise-address=100.0.0.2 \
    --tls-san=k3s.yesheng.de
```

举例

```sh
K3S_TOKEN='K100f9f17d4f6baf5a9c6e629f32ec434f6dea8be153fa9f686610c5f50ff865d7a::server:bb075722853859bf0d476729b8e03888'
curl -sfL https://get.k3s.io | K3S_TOKEN=$K3S_TOKEN sh -s - server \
    --server https://100.0.0.1:6443 \
    --node-ip=100.0.0.2 \
    --advertise-address=100.0.0.2 \
    --tls-san=k3s.yesheng.de
# 查看加入日志
# sudo journalctl -u k3s -f 
# 删除所有日志
# journalctl --vacuum-time=1s
```

### 7. 添加 Agent 节点

```bash
K3S_TOKEN="<上述 token>"
curl -sfL https://get.k3s.io | K3S_TOKEN=$K3S_TOKEN sh -s - agent \
    --server https://100.0.0.1:6443 \
    --node-ip=100.0.0.3
    --flannel-iface=netmaker    
```

举例

```sh
K3S_TOKEN='K100f9f17d4f6baf5a9c6e629f32ec434f6dea8be153fa9f686610c5f50ff865d7a::server:bb075722853859bf0d476729b8e03888'
/usr/local/bin/k3s-agent-uninstall.sh && curl -sfL https://get.k3s.io | K3S_TOKEN=$K3S_TOKEN sh -s - agent \
    --server https://100.0.0.1:6443 \
    --node-ip=100.0.0.18 \
    --flannel-iface=netmaker 
```


### 8. 初始化数据库和存储

用于部署 Netmaker 所需数据库及存储：

```sh
# 先安装持久化支持
# kubectl apply -f https://raw.githubusercontent.com/longhorn/longhorn/v1.9.0/deploy/longhorn.yaml
kubectl apply -f longhorn.yml 
helm repo add longhorn https://charts.longhorn.io
helm repo update
# 显式指定 kubeconfig 路径
export KUBECONFIG=/etc/rancher/k3s/k3s.yaml
helm install longhorn longhorn/longhorn --namespace longhorn-system  --version 1.9.0
```

> 如果未安装helm

```
curl https://raw.githubusercontent.com/helm/helm/main/scripts/get-helm-3 | bash
```

> 如果需要恢复数据

打开[网址](https://lh.yesheng.de/#/backupTarget)配置oss备份`Settings=>backupTarget=>Create Backup Target`

| 字段              | 值                            |
| ----------------- | ----------------------------- |
| url               | s3://longhorn-back@us-east-1/ |
| Credential Secret | longhorn-backup-secret        |

```sh
# 先手动通过UI面板恢复数据到volume
# 然后查看longhorn-restore-pvc.yml文件 保证要恢复的名字一致
# 应用pv资源
kubectl apply -f longhorn-restore-pvc.yml
# 获取pv状态
kubectl get pv
# 应该看到状态为 Available
# 接着修改需要恢复的yml文件 PersistentVolumeClaim 中的 spec.volumeName 应该改为和恢复的一致
# 应用容器链接恢复的pv
kubectl apply -f ssh.yml
```



### 1. 备份容器内现有 ssh.db 到本地

```
kubectl -n ssh cp deploy/ssh-deployment-547d6f7579-7cpzj:/app/data/ssh.db ./ssh.db.bak
```

### 2. 恢复/替换为你自己的 ssh.db

假设你有本地的 `ssh.db` 文件，执行：

```
kubectl -n ssh cp /opt/ssh/ssh.db ssh-deployment-547d6f7579-7cpzj:/app/data/ssh.db
kubectl -n ssh rollout restart deployment ssh-deployment
```

------

### 3. 检查权限（如遇到权限问题）

```
kubectl -n ssh exec -it deploy/ssh-deployment -- chown 1000:1000 /app/data/ssh.db
```

（如容器用 root 用户可省略）


------

### 卸载

**卸载Server**

```sh
/usr/local/bin/k3s-uninstall.sh
# 删除残留配置和证书
# rm -rf /etc/rancher /var/lib/rancher /var/lib/kubelet /var/lib/cni /var/run/flannel
```

**卸载Agent**

```
/usr/local/bin/k3s-agent-uninstall.sh
```



### 添加Haproxy和keepalived负载均衡

安装

```
sudo apt install haproxy keepalived -y
```

haproxy配置

```conf
global
    log /dev/log local0
    log /dev/log local1 notice
    maxconn 2000
    daemon

defaults
    log     global
    option  dontlognull
    timeout connect 5000
    timeout client  50000
    timeout server  50000

frontend https_frontend
    bind *:443
    mode tcp
    default_backend http_backend



backend http_backend
    mode tcp
    balance roundrobin
    server k3s1 100.0.0.1:443 check
    server k3s2 100.ping 0.0.2:443 check
    server k3s3 100.0.0.3:443 check
    
# 检查语法是否有错误   
#  sudo haproxy -c -f /etc/haproxy/haproxy.cfg
# 启动haproxy
#  sudo systemctl start haproxy
# 重启haproxy
#  sudo systemctl restart haproxy
# 停止haproxy
#  sudo systemctl stop haproxy
# 查看haproxy状态
#  sudo systemctl status haproxy
# 查看haproxy日志
#  sudo journalctl -u haproxy
# 查看haproxy配置文件
#  sudo haproxy -c -f /etc/haproxy/haproxy.cfg
# 查看haproxy版本
#  haproxy -v
# 查看haproxy帮助
#  haproxy -h

```

配置keepalive

```cfg


vrrp_instance VI_1 {
    state MASTER
    interface netmaker
    virtual_router_id 51
    priority 100
    advert_int 1
    authentication {
        auth_type PASS
        auth_pass SUq+xmsFg7SwoBwfCYuUFw==
    }
    virtual_ipaddress {
        100.0.0.100
    }
}


vrrp_instance VI_1 {
    state BACKUP
    interface netmaker
    virtual_router_id 51
    priority 90
    advert_int 1
    authentication {
        auth_type PASS
        auth_pass SUq+xmsFg7SwoBwfCYuUFw==
    }
    virtual_ipaddress {
        100.0.0.100
    }
}

# 重启Keepalived服务
# sudo systemctl restart keepalived
# 查看Keepalived状态
# sudo systemctl status keepalived
# 查看Keepalived日志
# sudo journalctl -u keepalived
# 查看Keepalived配置文件
# sudo keepalived -t -f /etc/keepalived/keepalived.conf
# 查看Keepalived版本
# keepalived -v                 
```
