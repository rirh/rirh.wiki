# NUMA架构与优化

> "NUMA就像大家庭，各房间都有自己的冰箱，串门拿东西总是慢半拍。聪明的管家会让大家就近取材，别老是跑远路。" —— 运维界郭德纲

## NUMA基础架构

### NUMA概念解析
NUMA（Non-Uniform Memory Access）就像城市规划，每个区域都有自己的商圈：

```bash
# 查看NUMA拓扑结构
numactl --hardware
lscpu | grep NUMA

# 查看NUMA节点详情
ls /sys/devices/system/node/
cat /proc/buddyinfo  # 每个节点的内存伙伴系统

# 查看CPU和内存分布
numactl --show
```

### NUMA拓扑分析
```bash
# 详细NUMA信息
cat > numa_info.sh << 'EOF'
#!/bin/bash

echo "=== NUMA拓扑分析 ==="

# 节点数量
node_count=$(numactl --hardware | grep "available:" | awk '{print $2}')
echo "NUMA节点数量: $node_count"

# 每个节点的CPU和内存
for node in $(seq 0 $((node_count-1))); do
    echo "节点 $node:"
    echo "  CPU: $(cat /sys/devices/system/node/node$node/cpulist)"
    echo "  内存: $(numactl --hardware | grep "node $node size" | awk '{print $4 $5}')"
    echo "  距离: $(numactl --hardware | grep "node distances" -A 10 | grep "node $node:" | cut -d: -f2)"
done

# PCI设备NUMA亲和性
echo "PCI设备分布:"
for dev in $(lspci | awk '{print $1}'); do
    numa_node=$(cat /sys/bus/pci/devices/0000:$dev/numa_node 2>/dev/null)
    if [ "$numa_node" != "" ] && [ "$numa_node" != "-1" ]; then
        device_name=$(lspci -s $dev | cut -d' ' -f2-)
        echo "  $dev (节点$numa_node): $device_name"
    fi
done
EOF

chmod +x numa_info.sh
```

### NUMA距离矩阵
NUMA距离就像地图上的距离，近的快，远的慢：

```bash
# 查看节点间距离
numactl --hardware | grep -A 10 "node distances"

# 解读距离值：
# 10：本地访问（最快）
# 20：相邻节点（中等）
# 40：远程节点（较慢）

# 测试实际延迟
numactl --cpubind=0 --membind=0 lat_mem_rd 1024 128  # 本地访问
numactl --cpubind=0 --membind=1 lat_mem_rd 1024 128  # 远程访问
```

## NUMA内存管理

### 内存分配策略
NUMA内存分配就像分房间，有本地优先、平均分配、指定分配等策略：

```bash
# 查看默认内存策略
cat /proc/self/numa_maps

# 本地分配策略（默认）
numactl --localalloc your_program

# 交错分配策略（负载均衡）
numactl --interleave=all your_program

# 绑定到特定节点
numactl --membind=0,1 your_program

# 首选节点分配
numactl --preferred=0 your_program
```

### 内存迁移机制
```bash
# 查看内存迁移统计
cat /proc/vmstat | grep numa

# 启用自动NUMA平衡
echo 1 > /proc/sys/kernel/numa_balancing
cat /proc/sys/kernel/numa_balancing_scan_delay_ms
cat /proc/sys/kernel/numa_balancing_scan_period_max_ms

# 手动页面迁移
migratepages PID from_node to_node

# 监控页面迁移
watch 'cat /proc/vmstat | grep numa_'
```

### 大页NUMA优化
```bash
# 为每个NUMA节点分配大页
echo 512 > /sys/devices/system/node/node0/hugepages/hugepages-2048kB/nr_hugepages
echo 512 > /sys/devices/system/node/node1/hugepages/hugepages-2048kB/nr_hugepages

# 查看各节点大页分布
cat /proc/meminfo | grep -i huge
cat /sys/devices/system/node/node*/meminfo | grep -i huge

# 应用绑定大页到特定节点
numactl --membind=0 --huge your_program
```

## CPU调度与NUMA

### CPU亲和性设置
CPU亲和性就像工作分配，让合适的人做合适的事：

```bash
# 查看进程CPU亲和性
taskset -cp PID

# 设置CPU亲和性到特定NUMA节点
# 假设节点0包含CPU 0-7
taskset -cp 0-7 PID

# 使用numactl同时设置CPU和内存亲和性
numactl --cpubind=0 --membind=0 your_program

# 查看CPU拓扑
lscpu -e
cat /proc/cpuinfo | grep -E "processor|physical id|core id"
```

### 调度器NUMA感知
```bash
# 查看NUMA调度域
cat /proc/sys/kernel/sched_domain/cpu0/domain*/name

# 调整NUMA调度参数
echo 0 > /proc/sys/kernel/sched_numa_balancing  # 禁用NUMA平衡
echo 1000 > /proc/sys/kernel/sched_migration_cost_ns  # 迁移成本

# 监控跨NUMA调度
cat /proc/schedstat
```

### 中断亲和性优化
网卡中断就像服务员，最好固定在一个区域服务：

```bash
# 查看中断分布
cat /proc/interrupts

# 查看网卡中断的NUMA节点
for irq in $(grep eth0 /proc/interrupts | cut -d: -f1); do
    echo "IRQ $irq NUMA节点: $(cat /proc/irq/$irq/numa_node)"
done

# 设置中断亲和性到特定NUMA节点
# 网卡在NUMA节点0，就把中断绑定到节点0的CPU
echo 0f > /proc/irq/24/smp_affinity  # CPU 0-3 (节点0)

# 自动化中断优化脚本
cat > irq_numa_optimize.sh << 'EOF'
#!/bin/bash

for nic in $(ls /sys/class/net/ | grep -v lo); do
    # 获取网卡的NUMA节点
    numa_node=$(cat /sys/class/net/$nic/device/numa_node 2>/dev/null)
    if [ "$numa_node" != "" ] && [ "$numa_node" != "-1" ]; then
        echo "优化网卡 $nic (NUMA节点 $numa_node)"
        
        # 获取该节点的CPU列表
        cpus=$(cat /sys/devices/system/node/node$numa_node/cpulist)
        
        # 设置网卡队列中断亲和性
        for irq in $(grep $nic /proc/interrupts | cut -d: -f1 | tr -d ' '); do
            echo "设置IRQ $irq 到CPU $cpus"
            echo $cpus > /proc/irq/$irq/smp_affinity_list
        done
    fi
done
EOF

chmod +x irq_numa_optimize.sh
```

## NUMA性能监控

### 核心监控指标
```bash
# 创建NUMA监控脚本
cat > numa_monitor.sh << 'EOF'
#!/bin/bash

while true; do
    echo "=== $(date) ==="
    
    # NUMA内存使用情况
    echo "NUMA内存分布:"
    numastat -m
    
    # 跨节点内存访问统计
    echo "跨节点访问统计:"
    cat /proc/vmstat | grep numa | head -10
    
    # 各节点内存压力
    echo "各节点内存状态:"
    for node in $(ls /sys/devices/system/node/ | grep node | sed 's/node//'); do
        free_mem=$(cat /sys/devices/system/node/node$node/meminfo | grep MemFree | awk '{print $4}')
        total_mem=$(cat /sys/devices/system/node/node$node/meminfo | grep MemTotal | awk '{print $4}')
        usage=$((100 - free_mem * 100 / total_mem))
        echo "  节点$node: 使用率 ${usage}%"
    done
    
    # NUMA平衡统计
    if [ -f /proc/sys/kernel/numa_balancing ]; then
        numa_balancing=$(cat /proc/sys/kernel/numa_balancing)
        echo "NUMA自动平衡: $numa_balancing"
        if [ "$numa_balancing" = "1" ]; then
            echo "页面迁移: $(cat /proc/vmstat | grep numa_pages_migrated | awk '{print $2}')"
        fi
    fi
    
    echo "===================="
    sleep 15
done
EOF

chmod +x numa_monitor.sh
```

### 应用NUMA分析
```bash
# 分析进程的NUMA使用情况
cat > process_numa_analysis.sh << 'EOF'
#!/bin/bash

if [ -z "$1" ]; then
    echo "用法: $0 <PID>"
    exit 1
fi

PID=$1

echo "=== 进程 $PID NUMA分析 ==="

# 进程基本信息
echo "进程信息:"
ps -p $PID -o pid,ppid,comm,psr

# CPU亲和性
echo "CPU亲和性:"
taskset -cp $PID

# 内存分布
echo "内存映射NUMA分布:"
cat /proc/$PID/numa_maps | head -20

# 内存统计
echo "各节点内存使用:"
for node in $(ls /sys/devices/system/node/ | grep node | sed 's/node//'); do
    mem_kb=$(cat /proc/$PID/numa_maps | awk -v n=$node '$0 ~ "N"n {sum += $1} END {print sum+0}')
    echo "  节点$node: ${mem_kb} KB"
done

# 如果支持，显示详细统计
if [ -f /proc/$PID/stat ]; then
    echo "调度统计:"
    cat /proc/$PID/schedstat
fi
EOF

chmod +x process_numa_analysis.sh
```

## 应用程序NUMA优化

### 数据库NUMA优化
数据库就像图书馆，要让读者就近找书：

```bash
# MySQL NUMA优化
cat > mysql_numa_optimize.sh << 'EOF'
#!/bin/bash

# 1. 启动时绑定NUMA节点
echo "启动MySQL并绑定到NUMA节点0:"
numactl --cpubind=0 --membind=0 mysqld_safe &

# 2. MySQL配置优化
cat >> /etc/mysql/mysql.conf.d/mysqld.cnf << 'MYSQL_EOF'
[mysqld]
# NUMA优化
innodb_numa_interleave = 1
# 内存池大小应该考虑NUMA节点内存
innodb_buffer_pool_size = 2G  # 不要超过单个节点内存
innodb_buffer_pool_instances = 4  # 根据CPU核数调整
MYSQL_EOF

echo "MySQL NUMA优化完成"
EOF

chmod +x mysql_numa_optimize.sh

# PostgreSQL NUMA优化
cat > postgres_numa_optimize.sh << 'EOF'
#!/bin/bash

# 绑定PostgreSQL到特定NUMA节点
echo "启动PostgreSQL并绑定到NUMA节点0:"
numactl --cpubind=0 --membind=0 su - postgres -c "pg_ctl start"

# PostgreSQL配置建议
cat >> /etc/postgresql/13/main/postgresql.conf << 'PG_EOF'
# NUMA友好配置
shared_buffers = 2GB          # 限制在单节点内存范围内
effective_cache_size = 6GB    # 根据本地节点内存调整
work_mem = 256MB              # 避免跨节点分配
maintenance_work_mem = 1GB
PG_EOF

echo "PostgreSQL NUMA优化完成"
EOF

chmod +x postgres_numa_optimize.sh
```

### Web服务器NUMA优化
```bash
# Nginx NUMA优化
cat > nginx_numa_optimize.sh << 'EOF'
#!/bin/bash

# 获取NUMA节点数量
numa_nodes=$(numactl --hardware | grep "available:" | awk '{print $2}')

# 为每个NUMA节点启动Nginx worker进程
cat > /etc/nginx/nginx.conf << 'NGINX_EOF'
user nginx;
worker_processes auto;
worker_cpu_affinity auto;

# 根据NUMA节点分配worker
events {
    worker_connections 1024;
    use epoll;
    multi_accept on;
}

http {
    # 其他配置...
}
NGINX_EOF

# 启动脚本，绑定到不同NUMA节点
for node in $(seq 0 $((numa_nodes-1))); do
    echo "在NUMA节点$node启动Nginx实例"
    numactl --cpubind=$node --membind=$node nginx -c /etc/nginx/nginx.conf
done
EOF

chmod +x nginx_numa_optimize.sh
```

### Java应用NUMA优化
Java应用就像大工厂，要合理分配车间：

```bash
# JVM NUMA优化
cat > java_numa_optimize.sh << 'EOF'
#!/bin/bash

# 获取NUMA信息
numa_nodes=$(numactl --hardware | grep "available:" | awk '{print $2}')
node_memory=$(numactl --hardware | grep "node 0 size" | awk '{print $4}')

# 计算合适的堆大小（不超过单节点内存的70%）
heap_size=$((node_memory * 70 / 100))

echo "优化Java应用NUMA设置"
echo "NUMA节点数: $numa_nodes"
echo "建议堆大小: ${heap_size}MB"

# JVM启动参数
JAVA_OPTS="-Xms${heap_size}m -Xmx${heap_size}m"
JAVA_OPTS="$JAVA_OPTS -XX:+UseG1GC"                    # G1垃圾收集器对NUMA友好
JAVA_OPTS="$JAVA_OPTS -XX:+UseNUMA"                    # 启用NUMA感知
JAVA_OPTS="$JAVA_OPTS -XX:+PreferContainerQuotaForCPUCount"  # 容器环境

# 启动应用
echo "启动命令:"
echo "numactl --cpubind=0 --membind=0 java $JAVA_OPTS -jar your-app.jar"
EOF

chmod +x java_numa_optimize.sh
```

## 虚拟化环境NUMA

### KVM虚拟机NUMA配置
虚拟机NUMA就像酒店分房，要让客人住得舒服：

```bash
# 查看宿主机NUMA拓扑
virsh nodeinfo
virsh capabilities | grep -A 20 topology

# 创建NUMA感知的虚拟机
cat > vm_numa_config.xml << 'EOF'
<domain type='kvm'>
  <name>numa-vm</name>
  <memory unit='KiB'>4194304</memory>  <!-- 4GB -->
  <vcpu placement='static'>4</vcpu>
  
  <cpu mode='host-model'>
    <numa>
      <cell id='0' cpus='0-1' memory='2097152' unit='KiB'/>
      <cell id='1' cpus='2-3' memory='2097152' unit='KiB'/>
    </numa>
  </cpu>
  
  <numatune>
    <memory mode='strict' nodeset='0'/>
    <memnode cellid='0' mode='strict' nodeset='0'/>
    <memnode cellid='1' mode='strict' nodeset='1'/>
  </numatune>
  
  <!-- 其他配置... -->
</domain>
EOF

# 启动NUMA优化的虚拟机
virsh define vm_numa_config.xml
virsh start numa-vm
```

### 容器NUMA优化
```bash
# Docker容器NUMA绑定
docker run -it --cpuset-cpus="0-3" --cpuset-mems="0" \
    --memory=2g your-image

# Kubernetes Pod NUMA配置
cat > numa-pod.yaml << 'EOF'
apiVersion: v1
kind: Pod
metadata:
  name: numa-pod
spec:
  containers:
  - name: app
    image: your-image
    resources:
      requests:
        memory: "2Gi"
        cpu: "2"
      limits:
        memory: "2Gi"
        cpu: "2"
  nodeSelector:
    numa.zone: "0"  # 选择特定NUMA节点
EOF
```

## NUMA故障排查

### 常见NUMA问题
```bash
# 1. 跨节点内存访问过多
echo "检查跨节点访问:"
cat /proc/vmstat | grep numa_foreign

# 2. 内存分配不均
echo "检查各节点内存使用:"
numastat -m

# 3. CPU和内存不在同一节点
echo "检查进程CPU/内存亲和性:"
for pid in $(pgrep your_process); do
    echo "进程 $pid:"
    taskset -cp $pid
    cat /proc/$pid/numa_maps | head -5
done

# 4. 中断分布不均
echo "检查中断分布:"
cat /proc/interrupts | grep -E "CPU|eth"
```

### NUMA性能问题诊断
```bash
# 创建NUMA性能诊断脚本
cat > numa_diagnosis.sh << 'EOF'
#!/bin/bash

echo "=== NUMA性能诊断 ==="

# 1. 系统NUMA配置检查
echo "1. NUMA配置检查:"
echo "  节点数量: $(numactl --hardware | grep available | awk '{print $2}')"
echo "  自动平衡: $(cat /proc/sys/kernel/numa_balancing)"

# 2. 跨节点访问统计
echo "2. 跨节点访问分析:"
numa_hit=$(cat /proc/vmstat | grep numa_hit | awk '{print $2}')
numa_miss=$(cat /proc/vmstat | grep numa_miss | awk '{print $2}')
numa_foreign=$(cat /proc/vmstat | grep numa_foreign | awk '{print $2}')

if [ $numa_hit -gt 0 ]; then
    miss_rate=$((numa_miss * 100 / (numa_hit + numa_miss)))
    foreign_rate=$((numa_foreign * 100 / (numa_hit + numa_miss)))
    echo "  本地命中率: $((100 - miss_rate))%"
    echo "  跨节点访问率: ${foreign_rate}%"
    
    if [ $miss_rate -gt 20 ]; then
        echo "  ⚠️  跨节点访问过多，考虑优化亲和性"
    fi
fi

# 3. 进程热点分析
echo "3. 高内存使用进程NUMA分析:"
ps aux --sort=-%mem | head -6 | tail -5 | while read line; do
    pid=$(echo $line | awk '{print $2}')
    comm=$(echo $line | awk '{print $11}')
    echo "  进程 $comm (PID: $pid):"
    
    # 检查CPU亲和性
    cpu_affinity=$(taskset -cp $pid 2>/dev/null | cut -d: -f2 | tr -d ' ')
    echo "    CPU亲和性: $cpu_affinity"
    
    # 检查内存分布
    if [ -f /proc/$pid/numa_maps ]; then
        echo "    内存分布:"
        cat /proc/$pid/numa_maps | awk '{
            for(i=2; i<=NF; i++) {
                if($i ~ /^N[0-9]+=/) {
                    split($i, arr, "=")
                    node = substr(arr[1], 2)
                    pages = arr[2]
                    print "      节点" node ": " pages " 页"
                }
            }
        }' | sort -n | head -4
    fi
done

echo "诊断完成!"
EOF

chmod +x numa_diagnosis.sh
```

## 高级NUMA优化技术

### 内存热插拔与NUMA
```bash
# 查看内存热插拔支持
cat /sys/devices/system/memory/auto_online_blocks

# 为特定NUMA节点添加内存
echo online_movable > /sys/devices/system/memory/memory32/state

# 内存迁移到指定节点
migratepages PID 1 0  # 从节点1迁移到节点0
```

### NUMA与大数据优化
```bash
# Hadoop NUMA优化
cat > hadoop_numa_optimize.sh << 'EOF'
#!/bin/bash

# DataNode绑定到本地存储的NUMA节点
for disk in $(df | grep -E "/data[0-9]+" | awk '{print $6}'); do
    # 获取磁盘对应的NUMA节点
    disk_dev=$(df $disk | tail -1 | awk '{print $1}' | sed 's/[0-9]*$//')
    numa_node=$(cat /sys/block/$(basename $disk_dev)/queue/numa_node 2>/dev/null)
    
    if [ "$numa_node" != "" ] && [ "$numa_node" != "-1" ]; then
        echo "启动DataNode绑定到NUMA节点 $numa_node (存储: $disk)"
        numactl --cpubind=$numa_node --membind=$numa_node \
            $HADOOP_HOME/bin/hdfs datanode &
    fi
done
EOF

chmod +x hadoop_numa_optimize.sh
```

## 生产环境最佳实践

### NUMA优化检查清单
```bash
cat > numa_checklist.sh << 'EOF'
#!/bin/bash

echo "=== NUMA优化检查清单 ==="

# 1. 硬件检查
echo "1. 硬件NUMA支持:"
numa_nodes=$(numactl --hardware | grep "available:" | awk '{print $2}')
if [ $numa_nodes -gt 1 ]; then
    echo "✓ 支持NUMA，节点数: $numa_nodes"
else
    echo "✗ 不支持NUMA或单节点系统"
    exit 0
fi

# 2. 内核配置检查
echo "2. 内核NUMA配置:"
if [ -f /proc/sys/kernel/numa_balancing ]; then
    numa_balancing=$(cat /proc/sys/kernel/numa_balancing)
    echo "✓ NUMA自动平衡: $numa_balancing"
else
    echo "⚠️ 内核不支持NUMA自动平衡"
fi

# 3. 应用亲和性检查
echo "3. 关键应用NUMA亲和性:"
for process in mysqld postgres nginx java; do
    pids=$(pgrep $process)
    if [ "$pids" != "" ]; then
        for pid in $pids; do
            cpu_affinity=$(taskset -cp $pid 2>/dev/null | cut -d: -f2 | tr -d ' ')
            echo "  $process (PID $pid): CPU $cpu_affinity"
        done
    fi
done

# 4. 中断分布检查
echo "4. 网卡中断NUMA分布:"
for nic in $(ls /sys/class/net/ | grep -v lo); do
    numa_node=$(cat /sys/class/net/$nic/device/numa_node 2>/dev/null)
    if [ "$numa_node" != "" ] && [ "$numa_node" != "-1" ]; then
        echo "  $nic: NUMA节点 $numa_node"
        # 检查中断是否在同一节点
        irq_count=0
        local_irq_count=0
        for irq in $(grep $nic /proc/interrupts | cut -d: -f1 | tr -d ' '); do
            irq_node=$(cat /proc/irq/$irq/numa_node 2>/dev/null)
            irq_count=$((irq_count + 1))
            if [ "$irq_node" = "$numa_node" ]; then
                local_irq_count=$((local_irq_count + 1))
            fi
        done
        if [ $irq_count -gt 0 ] && [ $local_irq_count -eq $irq_count ]; then
            echo "    ✓ 中断已优化"
        else
            echo "    ⚠️ 中断未优化 ($local_irq_count/$irq_count)"
        fi
    fi
done

# 5. 内存使用均衡性检查
echo "5. NUMA内存使用均衡性:"
total_mem=0
max_usage=0
min_usage=100

for node in $(seq 0 $((numa_nodes-1))); do
    total=$(cat /sys/devices/system/node/node$node/meminfo | grep MemTotal | awk '{print $4}')
    free=$(cat /sys/devices/system/node/node$node/meminfo | grep MemFree | awk '{print $4}')
    usage=$((100 - free * 100 / total))
    
    total_mem=$((total_mem + total))
    if [ $usage -gt $max_usage ]; then max_usage=$usage; fi
    if [ $usage -lt $min_usage ]; then min_usage=$usage; fi
    
    echo "  节点$node: ${usage}% 使用"
done

balance_diff=$((max_usage - min_usage))
if [ $balance_diff -lt 20 ]; then
    echo "✓ 内存使用较为均衡 (差异: ${balance_diff}%)"
else
    echo "⚠️ 内存使用不均衡 (差异: ${balance_diff}%)"
fi

echo "检查完成!"
EOF

chmod +x numa_checklist.sh
```

### 自动化NUMA优化部署
```bash
cat > auto_numa_deploy.sh << 'EOF'
#!/bin/bash

echo "=== 自动NUMA优化部署 ==="

# 检查NUMA支持
numa_nodes=$(numactl --hardware | grep "available:" | awk '{print $2}')
if [ $numa_nodes -le 1 ]; then
    echo "系统不支持NUMA或为单节点，退出优化"
    exit 0
fi

echo "检测到 $numa_nodes 个NUMA节点，开始优化..."

# 1. 内核参数优化
echo "1. 优化内核参数:"
cat > /etc/sysctl.d/99-numa.conf << 'SYSCTL_EOF'
# NUMA优化参数
kernel.numa_balancing = 1
kernel.numa_balancing_scan_delay_ms = 1000
kernel.numa_balancing_scan_period_max_ms = 60000
vm.zone_reclaim_mode = 0
SYSCTL_EOF
sysctl -p /etc/sysctl.d/99-numa.conf

# 2. 中断优化
echo "2. 优化网卡中断分布:"
./irq_numa_optimize.sh

# 3. 服务启动脚本优化
echo "3. 创建NUMA感知的服务启动脚本:"
mkdir -p /usr/local/bin

# MySQL启动脚本
cat > /usr/local/bin/mysql-numa-start << 'MYSQL_EOF'
#!/bin/bash
# 将MySQL绑定到NUMA节点0
exec numactl --cpubind=0 --membind=0 /usr/bin/mysqld_safe "$@"
MYSQL_EOF

# Nginx启动脚本
cat > /usr/local/bin/nginx-numa-start << 'NGINX_EOF'
#!/bin/bash
# 根据NUMA节点启动多个Nginx实例
numa_nodes=$(numactl --hardware | grep "available:" | awk '{print $2}')
for node in $(seq 0 $((numa_nodes-1))); do
    numactl --cpubind=$node --membind=$node nginx -c /etc/nginx/nginx.conf
done
NGINX_EOF

chmod +x /usr/local/bin/*-numa-start

# 4. 监控脚本部署
echo "4. 部署NUMA监控:"
cp numa_monitor.sh /usr/local/bin/
cp numa_diagnosis.sh /usr/local/bin/

# 5. Crontab监控任务
echo "5. 添加定期监控任务:"
(crontab -l 2>/dev/null; echo "*/10 * * * * /usr/local/bin/numa_diagnosis.sh >> /var/log/numa_check.log") | crontab -

echo "NUMA优化部署完成!"
echo "请重启相关服务以应用NUMA优化配置"
EOF

chmod +x auto_numa_deploy.sh
```

## 总结

NUMA优化就像城市规划：
- **就近原则**：让CPU和内存住在一个社区
- **均衡发展**：避免某个节点过度拥挤
- **交通优化**：减少跨节点的数据传输
- **持续监控**：定期检查各节点的健康状况

NUMA优化的黄金法则：
1. **亲和性为王**：CPU、内存、中断都要考虑局部性
2. **均衡胜过绑定**：有时候平均分配比严格绑定更好
3. **应用感知**：不同应用有不同的NUMA优化策略
4. **测量驱动**：先测量瓶颈，再针对性优化

NUMA优化是个精细活儿，做好了能显著提升性能，做不好反而会帮倒忙。关键是要理解你的应用特性和硬件架构。

下次咱们聊Swap机制，那可是内存不够时的救命稻草！
