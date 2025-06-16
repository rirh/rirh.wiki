# VPN与专线网络架构

得，网络这事儿吧，就跟搭台子一样。台子搭得稳，戏才能唱得好。VPN和专线就是咱们搭的这个台子，得让数据安安全全地从这头走到那头，还得保证不丢包、不掉线。

## VPN技术原理与分类

### 隧道技术基础

VPN说白了就是在公网上挖个隧道，数据在里头走，外头的人看不见。这技术有几种玩法：

**PPTP协议**
```bash
# PPTP服务端配置
echo "net.ipv4.ip_forward = 1" >> /etc/sysctl.conf
sysctl -p

# pptpd配置
cat > /etc/pptpd.conf << EOF
option /etc/ppp/pptpd-options
localip 192.168.100.1
remoteip 192.168.100.100-200
EOF
```

**L2TP/IPSec**
```bash
# strongSwan配置示例
cat > /etc/ipsec.conf << EOF
config setup
    charondebug="ike 1, knl 1, cfg 0"
    uniqueids=no

conn ikev2-vpn
    auto=add
    compress=no
    type=tunnel
    keyexchange=ikev2
    fragmentation=yes
    forceencaps=yes
    
    ike=aes256-sha1-modp1024,aes128-sha1-modp1024,3des-sha1-modp1024!
    esp=aes256-sha256-modp1024,aes256-sha1-modp1024,aes128-sha1-modp1024,3des-sha1-modp1024!
    
    dpdaction=clear
    dpddelay=300s
    rekey=no
    
    left=%any
    leftid=@vpn.example.com
    leftcert=vpn-server-cert.pem
    leftsendcert=always
    leftsubnet=0.0.0.0/0
    
    right=%any
    rightid=%any
    rightsourceip=10.10.10.0/24
    rightdns=8.8.8.8,8.8.4.4
    rightsendcert=never
    
    eap_identity=%identity
    authby=pubkey
EOF
```

**OpenVPN**
```bash
# 服务端配置
cat > /etc/openvpn/server.conf << EOF
port 1194
proto udp
dev tun

ca ca.crt
cert server.crt
key server.key
dh dh.pem

server 10.8.0.0 255.255.255.0
ifconfig-pool-persist ipp.txt

push "redirect-gateway def1 bypass-dhcp"
push "dhcp-option DNS 8.8.8.8"
push "dhcp-option DNS 8.8.4.4"

keepalive 10 120
tls-auth ta.key 0
cipher AES-256-CBC
compress lz4-v2
push "compress lz4-v2"

max-clients 100
user nobody
group nogroup

persist-key
persist-tun

status openvpn-status.log
verb 3
explicit-exit-notify 1
EOF
```

### WireGuard现代化方案

WireGuard这玩意儿是新时代的产物，配置简单，性能爆表：

```bash
# 服务端配置
cat > /etc/wireguard/wg0.conf << EOF
[Interface]
PrivateKey = SERVER_PRIVATE_KEY
Address = 10.0.0.1/24
ListenPort = 51820
PostUp = iptables -A FORWARD -i %i -j ACCEPT; iptables -A FORWARD -o %i -j ACCEPT; iptables -t nat -A POSTROUTING -o eth0 -j MASQUERADE
PostDown = iptables -D FORWARD -i %i -j ACCEPT; iptables -D FORWARD -o %i -j ACCEPT; iptables -t nat -D POSTROUTING -o eth0 -j MASQUERADE

[Peer]
PublicKey = CLIENT_PUBLIC_KEY
AllowedIPs = 10.0.0.2/32

[Peer]
PublicKey = CLIENT2_PUBLIC_KEY
AllowedIPs = 10.0.0.3/32
EOF

# 启动服务
systemctl enable wg-quick@wg0
systemctl start wg-quick@wg0
```

**客户端配置**
```bash
cat > client.conf << EOF
[Interface]
PrivateKey = CLIENT_PRIVATE_KEY
Address = 10.0.0.2/24
DNS = 8.8.8.8

[Peer]
PublicKey = SERVER_PUBLIC_KEY
Endpoint = vpn.example.com:51820
AllowedIPs = 0.0.0.0/0
PersistentKeepalive = 25
EOF
```

## 专线网络架构设计

### MPLS VPN架构

MPLS这玩意儿是运营商的拿手好戏，企业级的大杀器：

```bash
# PE路由器配置示例（Cisco）
# VRF配置
ip vrf VPN_A
 rd 65001:100
 route-target export 65001:100
 route-target import 65001:100

# 接口配置
interface GigabitEthernet0/1
 ip vrf forwarding VPN_A
 ip address 192.168.1.1 255.255.255.0

# BGP配置
router bgp 65001
 address-family vpnv4
  neighbor 10.0.0.2 activate
  neighbor 10.0.0.2 send-community extended
 
 address-family ipv4 vrf VPN_A
  redistribute connected
  neighbor 192.168.1.2 remote-as 65002
  neighbor 192.168.1.2 activate
```

### SD-WAN智能选路

SD-WAN这技术现在火得很，自动选路、智能调度：

```yaml
# VeloCloud配置示例
edges:
  - name: "Branch-Beijing"
    model: "edge-620"
    interfaces:
      - name: "GE1"
        type: "wan"
        addressing: "dhcp"
        overlay: "public-internet"
      - name: "GE2"
        type: "wan"
        addressing: "static"
        ip: "192.168.100.1/30"
        overlay: "mpls"
      - name: "GE3"
        type: "lan"
        ip: "10.1.0.1/24"
    
    policies:
      - name: "Business-Critical"
        priority: 1
        applications: ["SAP", "Oracle", "Video-Conf"]
        path_selection: "mpls-preferred"
        
      - name: "Best-Effort"
        priority: 2
        applications: ["Web", "Email"]
        path_selection: "internet-first"
```

### 混合云专线连接

**AWS Direct Connect配置**
```bash
# 创建虚拟接口
aws directconnect create-virtual-interface \
  --connection-id dxcon-fg5678gh \
  --new-virtual-interface \
  vlan=100,virtualInterfaceName=Production-VIF,virtualInterfaceType=private,asn=65000,authKey=your-bgp-auth-key,amazonAddress=192.168.1.1/30,customerAddress=192.168.1.2/30,addressFamily=ipv4,directConnectGatewayId=dxgw-fg5678gh

# BGP路由宣告
router bgp 65000
 neighbor 192.168.1.1 remote-as 64512
 neighbor 192.168.1.1 description AWS-DX-BGP
 address-family ipv4 unicast
  network 10.0.0.0 mask 255.255.0.0
  neighbor 192.168.1.1 activate
```

**阿里云高速通道配置**
```bash
# 物理专线配置
aliyuncli ecs CreatePhysicalConnection \
  --RegionId cn-beijing \
  --AccessPointId ap-cn-beijing-ft-A \
  --LineOperator CT \
  --BandWidth 1000 \
  --PeerLocation "IDC-Beijing-01" \
  --PortType 1000Base-LX \
  --Description "Production-Link"

# 边界路由器配置
router bgp 65001
 bgp router-id 10.0.0.1
 neighbor 192.168.255.1 remote-as 45104
 neighbor 192.168.255.1 description Aliyun-VBR
 address-family ipv4 unicast
  network 172.16.0.0 mask 255.255.0.0
  neighbor 192.168.255.1 activate
```

## 网络安全与访问控制

### IPSec策略配置

IPSec这玩意儿是数据加密的金钟罩：

```bash
# strongSwan站点到站点VPN
cat > /etc/ipsec.conf << EOF
conn site-to-site
    leftsubnet=192.168.1.0/24
    leftid=@beijing.company.com
    left=203.0.113.1
    leftfirewall=yes
    
    rightsubnet=192.168.2.0/24
    rightid=@shanghai.company.com
    right=203.0.113.2
    
    ike=aes256-sha256-modp2048
    esp=aes256-sha256
    keyexchange=ikev2
    auto=start
    type=tunnel
    authby=secret
EOF

cat > /etc/ipsec.secrets << EOF
203.0.113.1 203.0.113.2 : PSK "your-very-strong-preshared-key"
EOF
```

### 零信任网络架构

零信任这概念现在挺火，就是谁都不信任，验证了再说：

```yaml
# Istio零信任配置示例
apiVersion: security.istio.io/v1beta1
kind: PeerAuthentication
metadata:
  name: default
  namespace: production
spec:
  mtls:
    mode: STRICT

---
apiVersion: security.istio.io/v1beta1
kind: AuthorizationPolicy
metadata:
  name: frontend-policy
  namespace: production
spec:
  selector:
    matchLabels:
      app: frontend
  rules:
  - from:
    - source:
        principals: ["cluster.local/ns/production/sa/backend"]
  - to:
    - operation:
        methods: ["GET", "POST"]
```

### 网络访问控制列表

ACL配置得精细点，该放行的放行，该拦截的拦截：

```bash
# Cisco ASA防火墙配置
object-group network INTERNAL_NETWORKS
 network-object 192.168.0.0 255.255.0.0
 network-object 10.0.0.0 255.0.0.0

object-group service BUSINESS_APPS
 service-object tcp destination eq 443
 service-object tcp destination eq 22
 service-object tcp destination eq 3389

access-list OUTSIDE_IN extended permit object-group BUSINESS_APPS object-group INTERNAL_NETWORKS any
access-list OUTSIDE_IN extended deny ip any any log

access-group OUTSIDE_IN in interface outside
```

## 性能优化与监控

### 带宽管理与QoS

流量整形这活儿得做细致了：

```bash
# Linux TC流量控制
# 创建根队列
tc qdisc add dev eth0 root handle 1: htb default 30

# 主要类别
tc class add dev eth0 parent 1: classid 1:1 htb rate 1000mbit
tc class add dev eth0 parent 1:1 classid 1:10 htb rate 500mbit ceil 800mbit # 关键业务
tc class add dev eth0 parent 1:1 classid 1:20 htb rate 300mbit ceil 600mbit # 普通业务
tc class add dev eth0 parent 1:1 classid 1:30 htb rate 200mbit ceil 400mbit # 尽力而为

# SFQ公平队列
tc qdisc add dev eth0 parent 1:10 handle 10: sfq perturb 10
tc qdisc add dev eth0 parent 1:20 handle 20: sfq perturb 10
tc qdisc add dev eth0 parent 1:30 handle 30: sfq perturb 10

# 过滤器规则
tc filter add dev eth0 protocol ip parent 1:0 prio 1 u32 match ip dport 443 0xffff flowid 1:10
tc filter add dev eth0 protocol ip parent 1:0 prio 2 u32 match ip dport 22 0xffff flowid 1:10
tc filter add dev eth0 protocol ip parent 1:0 prio 3 u32 match ip dport 80 0xffff flowid 1:20
```

### 网络监控与告警

监控这事儿得做到心里有数：

```python
#!/usr/bin/env python3
"""
VPN连接状态监控脚本
"""
import subprocess
import json
import time
from datetime import datetime

class VPNMonitor:
    def __init__(self):
        self.vpn_configs = [
            {"name": "Beijing-Shanghai", "endpoint": "vpn1.company.com", "port": 1194},
            {"name": "Beijing-Guangzhou", "endpoint": "vpn2.company.com", "port": 1194}
        ]
    
    def check_openvpn_status(self):
        """检查OpenVPN连接状态"""
        try:
            result = subprocess.run(['systemctl', 'is-active', 'openvpn@server'], 
                                  capture_output=True, text=True)
            return result.stdout.strip() == 'active'
        except Exception as e:
            print(f"检查OpenVPN状态失败: {e}")
            return False
    
    def check_wireguard_peers(self):
        """检查WireGuard对等节点"""
        try:
            result = subprocess.run(['wg', 'show', 'all', 'dump'], 
                                  capture_output=True, text=True)
            peers = []
            for line in result.stdout.strip().split('\n'):
                if line and not line.startswith('wg0'):
                    parts = line.split('\t')
                    if len(parts) >= 5:
                        peers.append({
                            'public_key': parts[0][:16] + '...',
                            'endpoint': parts[2] if parts[2] != '(none)' else 'N/A',
                            'latest_handshake': int(parts[4]) if parts[4] != '0' else 0,
                            'transfer_rx': int(parts[5]),
                            'transfer_tx': int(parts[6])
                        })
            return peers
        except Exception as e:
            print(f"检查WireGuard状态失败: {e}")
            return []
    
    def test_connectivity(self, target_ip="8.8.8.8"):
        """测试网络连通性"""
        try:
            result = subprocess.run(['ping', '-c', '3', target_ip], 
                                  capture_output=True, text=True)
            return result.returncode == 0
        except Exception:
            return False
    
    def get_bandwidth_usage(self, interface="tun0"):
        """获取接口带宽使用情况"""
        try:
            with open(f'/sys/class/net/{interface}/statistics/rx_bytes', 'r') as f:
                rx_bytes = int(f.read().strip())
            with open(f'/sys/class/net/{interface}/statistics/tx_bytes', 'r') as f:
                tx_bytes = int(f.read().strip())
            return {"rx_bytes": rx_bytes, "tx_bytes": tx_bytes}
        except Exception:
            return {"rx_bytes": 0, "tx_bytes": 0}
    
    def generate_report(self):
        """生成监控报告"""
        report = {
            "timestamp": datetime.now().isoformat(),
            "openvpn_active": self.check_openvpn_status(),
            "wireguard_peers": self.check_wireguard_peers(),
            "connectivity": self.test_connectivity(),
            "bandwidth": self.get_bandwidth_usage()
        }
        
        print(json.dumps(report, indent=2, ensure_ascii=False))
        return report

if __name__ == "__main__":
    monitor = VPNMonitor()
    while True:
        monitor.generate_report()
        time.sleep(60)  # 每分钟检查一次
```

### 故障自动切换

网络这东西说断就断，自动切换得安排上：

```bash
#!/bin/bash
# VPN故障自动切换脚本

PRIMARY_VPN="vpn-primary"
BACKUP_VPN="vpn-backup"
CHECK_INTERVAL=30
FAIL_COUNT=0
MAX_FAILS=3

function check_vpn_status() {
    local vpn_name=$1
    systemctl is-active --quiet $vpn_name
    return $?
}

function switch_to_backup() {
    echo "$(date): 主VPN连接失败，切换到备用VPN"
    systemctl stop $PRIMARY_VPN
    systemctl start $BACKUP_VPN
    
    # 更新路由表
    ip route del default
    ip route add default via 10.8.1.1 dev tun1
    
    # 发送告警
    curl -X POST "https://hooks.slack.com/services/YOUR/SLACK/WEBHOOK" \
         -H 'Content-type: application/json' \
         --data '{"text":"VPN已切换到备用线路"}'
}

function switch_to_primary() {
    echo "$(date): 主VPN连接恢复，切换回主线路"
    systemctl stop $BACKUP_VPN
    systemctl start $PRIMARY_VPN
    
    # 恢复路由表
    ip route del default
    ip route add default via 10.8.0.1 dev tun0
}

while true; do
    if check_vpn_status $PRIMARY_VPN; then
        FAIL_COUNT=0
        if systemctl is-active --quiet $BACKUP_VPN; then
            switch_to_primary
        fi
    else
        FAIL_COUNT=$((FAIL_COUNT + 1))
        if [ $FAIL_COUNT -ge $MAX_FAILS ]; then
            if ! systemctl is-active --quiet $BACKUP_VPN; then
                switch_to_backup
            fi
        fi
    fi
    
    sleep $CHECK_INTERVAL
done
```

## 企业级最佳实践

### 多活数据中心互联

企业规模大了，多个数据中心得连起来：

```yaml
# 多活架构配置示例
data_centers:
  beijing:
    primary_links:
      - type: "mpls"
        bandwidth: "10Gbps"
        provider: "china-telecom"
      - type: "internet"
        bandwidth: "5Gbps"
        provider: "china-unicom"
    
    subnets:
      management: "10.1.0.0/24"
      application: "10.1.100.0/22"
      database: "10.1.200.0/24"
  
  shanghai:
    primary_links:
      - type: "mpls"
        bandwidth: "10Gbps"
        provider: "china-telecom"
      - type: "dwdm"
        bandwidth: "100Gbps"
        provider: "self-build"
    
    subnets:
      management: "10.2.0.0/24"
      application: "10.2.100.0/22"
      database: "10.2.200.0/24"

inter_dc_routing:
  protocols: ["OSPF", "BGP"]
  redundancy: "dual-path"
  failover_time: "< 50ms"
```

### 网络安全合规要求

合规这事儿现在越来越严，该做的得做到位：

```bash
# 网络安全审计配置
cat > /etc/rsyslog.d/50-network-audit.conf << EOF
# 记录所有网络连接
kern.info                               /var/log/network-audit.log

# VPN连接日志
local0.*                                /var/log/vpn-audit.log
EOF

# iptables规则记录
iptables -A INPUT -j LOG --log-prefix "INPUT-DROP: " --log-level 4
iptables -A FORWARD -j LOG --log-prefix "FORWARD-DROP: " --log-level 4

# 启用连接跟踪
echo 'net.netfilter.nf_conntrack_acct = 1' >> /etc/sysctl.conf
```

总之这网络架构这活儿，就得像搭戏台子一样，基础打牢，台子搭稳。VPN也好，专线也罢，核心就是安全、稳定、高效。该用什么技术用什么技术，该做什么优化做什么优化，别怕麻烦，一步一个脚印地来。网络通了，业务才能跑得顺。

记住了，网络是基础设施的基础，这玩意儿出问题，后果那是相当严重的。所以监控要到位，备份要充足，故障处理要及时。做运维的，网络这一关必须过得硬！
