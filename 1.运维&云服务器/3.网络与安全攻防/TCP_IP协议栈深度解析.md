# TCP/IP协议栈深度解析

## 开场白
各位师父，今天咱们说说TCP/IP协议栈这门手艺。就像郭老师说相声需要逗哏捧哏配合，网络通信也得靠各层协议精密配合。别看平时上网刷抖音点个赞就完事儿，背后这TCP/IP四层协议栈忙得跟什么似的。

## 一、协议栈四层架构（从下往上，地基要打牢）

### 1. 链路层（Link Layer）- 邻里关系
```bash
# 查看网卡信息，就像看邻居家门牌号
ip link show
ethtool eth0                    # 查看网卡详细信息
ifconfig eth0                   # 老式查看方法

# 抓包看二层帧结构
tcpdump -i eth0 -e -n          # -e显示以太网头部
```

**核心机制：**
- **以太网帧格式**：目的MAC(6) + 源MAC(6) + 类型(2) + 数据(46-1500) + CRC(4)
- **ARP协议**：IP找MAC，就像通过身份证号找家庭住址
- **交换机工作原理**：MAC地址表学习，洪泛转发

### 2. 网络层（Network Layer）- 快递路由
```bash
# 路由表就是快递员的地图册
route -n
ip route show
netstat -rn

# 追踪数据包路径，看快递走了哪些中转站
traceroute google.com
mtr google.com                  # 更强大的路由追踪

# IP头部分析
tcpdump -i any -n -v icmp       # 看ICMP包的IP头部
```

**IP头部关键字段：**
- **TTL（生存时间）**：防止包在网络中无限转圈，每跳减1
- **协议字段**：1=ICMP, 6=TCP, 17=UDP
- **分片标识**：大包拆分重组标识

### 3. 传输层（Transport Layer）- 送货保障

#### TCP：可靠的顺丰快递
```bash
# TCP连接状态监控
ss -tnlp                        # 查看TCP监听端口
netstat -tnlp                   # 老版本命令

# TCP连接跟踪
ss -tn state established        # 只看已建立连接
ss -tn '( dport = :80 or sport = :80 )'  # 只看80端口

# TCP参数调优（重点来了）
sysctl net.ipv4.tcp_congestion_control     # 拥塞控制算法
echo 'bbr' > /proc/sys/net/ipv4/tcp_congestion_control
```

**TCP三次握手深度剖析：**
```
客户端 -> 服务端: SYN=1, seq=x          "老板，能进来吗？"
服务端 -> 客户端: SYN=1, ACK=1, seq=y, ack=x+1  "可以，你也准备好了吗？"
客户端 -> 服务端: ACK=1, seq=x+1, ack=y+1       "准备好了，开始干活！"
```

#### UDP：不保证送达的普通快递
```bash
# UDP连接监控
ss -unlp                        # UDP监听端口
netstat -unlp

# UDP丢包监控（重要）
netstat -su | grep -i udp       # UDP统计信息
cat /proc/net/snmp | grep Udp    # 更详细的UDP统计
```

### 4. 应用层（Application Layer）- 业务逻辑

## 二、网络性能监控与调优（重中之重）

### 1. 网络连接监控
```bash
# 连接数统计脚本
cat > /tmp/conn_monitor.sh << 'EOF'
#!/bin/bash
echo "=== TCP连接状态统计 ==="
ss -tan | awk 'NR>1 {state[$1]++} END {for(i in state) print i, state[i]}'

echo "=== 连接数TOP10 ==="
ss -tan | awk 'NR>1 {split($4,a,":"); ip=a[1]; conn[ip]++} END {for(i in conn) print conn[i], i}' | sort -nr | head -10

echo "=== TIME_WAIT连接数 ==="
ss -tan state time-wait | wc -l
EOF
chmod +x /tmp/conn_monitor.sh
```

### 2. 网络带宽监控
```bash
# 实时网络流量监控
iftop -i eth0                   # 按连接显示流量
nethogs                        # 按进程显示流量
iptraf-ng                      # 综合网络监控

# 带宽测试
iperf3 -s                      # 服务端
iperf3 -c server_ip -t 60      # 客户端测试60秒
```

### 3. 网络延迟与丢包监控
```bash
# 持续ping监控脚本
cat > /tmp/network_latency.sh << 'EOF'
#!/bin/bash
target=${1:-8.8.8.8}
log_file="/var/log/network_latency.log"

while true; do
    timestamp=$(date '+%Y-%m-%d %H:%M:%S')
    ping_result=$(ping -c 1 -W 1 $target 2>/dev/null | grep 'time=' | awk -F'time=' '{print $2}' | awk '{print $1}')
    
    if [[ -n "$ping_result" ]]; then
        echo "$timestamp $target $ping_result" >> $log_file
    else
        echo "$timestamp $target TIMEOUT" >> $log_file
    fi
    sleep 1
done
EOF
```

## 三、TCP性能调优实战（生产环境必备）

### 1. 内核参数调优
```bash
# TCP缓冲区调优
cat >> /etc/sysctl.conf << 'EOF'
# TCP接收缓冲区
net.core.rmem_default = 262144
net.core.rmem_max = 16777216
net.ipv4.tcp_rmem = 4096 87380 16777216

# TCP发送缓冲区
net.core.wmem_default = 262144  
net.core.wmem_max = 16777216
net.ipv4.tcp_wmem = 4096 87380 16777216

# 连接队列优化
net.core.somaxconn = 32768              # 监听队列最大长度
net.core.netdev_max_backlog = 32768     # 网卡队列长度
net.ipv4.tcp_max_syn_backlog = 32768    # SYN队列长度

# TIME_WAIT优化
net.ipv4.tcp_tw_reuse = 1               # TIME_WAIT重用
net.ipv4.tcp_fin_timeout = 10           # FIN_WAIT_2超时时间

# 拥塞控制
net.ipv4.tcp_congestion_control = bbr   # 使用BBR算法
EOF

sysctl -p                               # 应用配置
```

### 2. 高并发场景优化
```bash
# 文件描述符限制
echo "* soft nofile 1048576" >> /etc/security/limits.conf
echo "* hard nofile 1048576" >> /etc/security/limits.conf

# 端口范围扩大
echo "net.ipv4.ip_local_port_range = 1024 65535" >> /etc/sysctl.conf

# TCP连接跟踪优化
echo "net.netfilter.nf_conntrack_max = 1000000" >> /etc/sysctl.conf
echo "net.netfilter.nf_conntrack_tcp_timeout_established = 300" >> /etc/sysctl.conf
```

## 四、网络故障排查神器

### 1. 抓包分析（最强调试工具）
```bash
# 抓包保存分析
tcpdump -i any -w /tmp/network.pcap port 80
tcpdump -i any -A port 80               # 显示ASCII内容

# 过滤特定流量
tcpdump -i any host 192.168.1.100 and port 22
tcpdump -i any 'tcp[tcpflags] & tcp-syn != 0'  # 只抓SYN包

# Wireshark命令行版本
tshark -i eth0 -f "port 80" -T fields -e ip.src -e ip.dst -e tcp.srcport -e tcp.dstport
```

### 2. 连接问题诊断
```bash
# 检查端口是否开放
nc -zv target_ip 80                    # 端口连通性测试
telnet target_ip 80                    # 交互式连接测试

# 检查DNS解析
nslookup domain.com
dig domain.com +trace                  # 追踪DNS解析过程

# 路由追踪
traceroute -T -p 80 target_ip          # TCP方式追踪
```

### 3. 网络性能诊断脚本
```bash
cat > /tmp/network_diag.sh << 'EOF'
#!/bin/bash
echo "=== 网络接口状态 ==="
ip link show | grep -E "(UP|DOWN)"

echo "=== TCP连接统计 ==="
ss -s

echo "=== 网络错误统计 ==="
ip -s link show | grep -A1 -B1 errors

echo "=== TCP重传率 ==="
cat /proc/net/netstat | grep TcpExt | head -1 > /tmp/tcp_header
cat /proc/net/netstat | grep TcpExt | tail -1 > /tmp/tcp_values
paste /tmp/tcp_header /tmp/tcp_values | tr '\t' '\n' | grep -A1 -B1 Retrans

echo "=== 连接跟踪表使用情况 ==="
cat /proc/sys/net/netfilter/nf_conntrack_count 2>/dev/null || echo "conntrack not enabled"
cat /proc/sys/net/netfilter/nf_conntrack_max 2>/dev/null || echo "conntrack not enabled"
EOF
chmod +x /tmp/network_diag.sh
```

## 五、生产环境最佳实践

### 1. 网络监控告警
```bash
# 网络异常监控脚本
cat > /tmp/network_alert.sh << 'EOF'
#!/bin/bash
# 配置告警阈值
MAX_RETRANS_RATE=5      # TCP重传率阈值(%)
MAX_TIME_WAIT=10000     # TIME_WAIT连接数阈值
MAX_PACKET_LOSS=1       # 丢包率阈值(%)

# 检查TCP重传率
retrans_rate=$(cat /proc/net/netstat | grep TcpExt | tail -1 | awk '{print ($12+$13)*100/$10}' 2>/dev/null | cut -d. -f1)
if [[ $retrans_rate -gt $MAX_RETRANS_RATE ]]; then
    echo "ALERT: TCP重传率过高: ${retrans_rate}%"
fi

# 检查TIME_WAIT连接数
time_wait_count=$(ss -tan state time-wait | wc -l)
if [[ $time_wait_count -gt $MAX_TIME_WAIT ]]; then
    echo "ALERT: TIME_WAIT连接数过多: $time_wait_count"
fi

# 检查网络丢包
packet_loss=$(ping -c 10 8.8.8.8 | grep 'packet loss' | awk '{print $6}' | sed 's/%//')
if [[ ${packet_loss%.*} -gt $MAX_PACKET_LOSS ]]; then
    echo "ALERT: 网络丢包率过高: ${packet_loss}%"
fi
EOF
```

### 2. 网络安全加固
```bash
# 防止SYN洪水攻击
echo "net.ipv4.tcp_syncookies = 1" >> /etc/sysctl.conf
echo "net.ipv4.tcp_max_syn_backlog = 32768" >> /etc/sysctl.conf
echo "net.ipv4.tcp_synack_retries = 3" >> /etc/sysctl.conf

# 防止IP欺骗
echo "net.ipv4.conf.all.rp_filter = 1" >> /etc/sysctl.conf
echo "net.ipv4.conf.default.rp_filter = 1" >> /etc/sysctl.conf

# 禁用ICMP重定向
echo "net.ipv4.conf.all.accept_redirects = 0" >> /etc/sysctl.conf
echo "net.ipv4.conf.all.send_redirects = 0" >> /etc/sysctl.conf
```

## 总结
TCP/IP协议栈就像一套精密的快递系统，每一层都有自己的职责。作为高级运维，不仅要会用，更要会调优、会排查。记住：**抓包是万能的，日志是真相的，监控是预防的**。

网络出了问题别慌，按层排查：先看物理连接，再看路由转发，然后看传输质量，最后查应用逻辑。十有八九能找到问题根源。

下回咱们聊网络安全与防护机制，敬请期待！
