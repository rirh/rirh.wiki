# Swap机制深度剖析

> "Swap就像信用卡，救急的时候很香，用多了就要还债。聪明的运维不会让系统欠太多债，否则还起来就痛苦了。" —— 运维界郭德纲

## Swap基础原理

### Swap机制概述
Swap交换空间就像银行的信贷业务，内存不够的时候临时借用硬盘空间：

```bash
# 查看Swap使用情况
free -h
swapon -s
cat /proc/swaps

# 查看Swap详细信息
cat /proc/meminfo | grep -i swap

# 查看各进程Swap使用
for pid in $(ps -eo pid --no-headers); do
    if [ -f /proc/$pid/smaps ]; then
        swap=$(grep -i swap /proc/$pid/smaps 2>/dev/null | awk '{sum+=$2} END {print sum+0}')
        if [ $swap -gt 0 ]; then
            comm=$(cat /proc/$pid/comm 2>/dev/null)
            echo "进程 $pid ($comm): ${swap} KB"
        fi
    fi
done | sort -k3 -nr | head -10
```

### Swap类型对比
Swap有三种类型，就像借钱有找银行、找朋友、找小贷的区别：

```bash
# 1. Swap分区（传统方式，性能最好）
fdisk -l | grep -i swap
mkswap /dev/sdb1
swapon /dev/sdb1

# 2. Swap文件（灵活方便，性能稍差）
dd if=/dev/zero of=/swapfile bs=1G count=4
chmod 600 /swapfile
mkswap /swapfile
swapon /swapfile

# 3. zswap（内存压缩，性能最优但功能有限）
echo 1 > /sys/module/zswap/parameters/enabled
echo lz4 > /sys/module/zswap/parameters/compressor
echo zbud > /sys/module/zswap/parameters/zpool
```

### Swappiness参数详解
swappiness就像消费观念，决定了系统多容易"刷信用卡"：

```bash
# 查看当前swappiness
cat /proc/sys/vm/swappiness

# swappiness取值含义：
# 0：   除非内存耗尽，否则不用swap（推荐数据库）
# 1：   最小化swap使用（推荐大多数服务器）
# 10：  较少使用swap
# 60：  默认值，均衡使用
# 100： 积极使用swap（适合桌面环境）

# 临时调整
echo 1 > /proc/sys/vm/swappiness

# 永久调整
echo "vm.swappiness = 1" >> /etc/sysctl.conf
sysctl -p
```

## Swap性能监控

### 核心监控指标
```bash
# 创建Swap监控脚本
cat > swap_monitor.sh << 'EOF'
#!/bin/bash

while true; do
    echo "=== $(date) ==="
    
    # Swap使用概况
    echo "Swap使用情况:"
    free -h | grep -E "Mem|Swap"
    
    # Swap使用率计算
    swap_total=$(cat /proc/meminfo | grep SwapTotal | awk '{print $2}')
    swap_free=$(cat /proc/meminfo | grep SwapFree | awk '{print $2}')
    if [ $swap_total -gt 0 ]; then
        swap_used=$((swap_total - swap_free))
        swap_usage=$((swap_used * 100 / swap_total))
        echo "Swap使用率: ${swap_usage}%"
    else
        echo "未配置Swap"
    fi
    
    # Swap I/O统计
    echo "Swap I/O统计:"
    sar -W 1 1 | tail -1 | awk '{
        if (NF > 3) print "换入: " $2 " 页/秒, 换出: " $3 " 页/秒"
    }'
    
    # 内存压力
    echo "内存压力指标:"
    vmstat 1 2 | tail -1 | awk '{
        print "空闲内存: " $4 " KB"
        print "缓存: " $6 " KB" 
        print "换入: " $7 " KB/s"
        print "换出: " $8 " KB/s"
    }'
    
    # 最消耗Swap的进程
    echo "Swap使用TOP 5进程:"
    for pid in $(ps -eo pid --no-headers | head -50); do
        if [ -f /proc/$pid/smaps ]; then
            swap=$(grep -i swap /proc/$pid/smaps 2>/dev/null | awk '{sum+=$2} END {print sum+0}')
            if [ $swap -gt 1024 ]; then  # 大于1MB才显示
                comm=$(cat /proc/$pid/comm 2>/dev/null || echo "unknown")
                echo "$swap $pid $comm"
            fi
        fi
    done | sort -nr | head -5 | while read swap pid comm; do
        echo "  $comm (PID $pid): $((swap/1024)) MB"
    done
    
    echo "===================="
    sleep 30
done
EOF

chmod +x swap_monitor.sh
```

### Swap压力分析
```bash
# 创建Swap压力分析工具
cat > swap_pressure_analysis.sh << 'EOF'
#!/bin/bash

echo "=== Swap压力分析 ==="

# 1. 内存压力评估
total_mem=$(cat /proc/meminfo | grep MemTotal | awk '{print $2}')
avail_mem=$(cat /proc/meminfo | grep MemAvailable | awk '{print $2}')
mem_pressure=$((100 - avail_mem * 100 / total_mem))

echo "1. 内存压力评估:"
echo "  总内存: $((total_mem/1024)) MB"
echo "  可用内存: $((avail_mem/1024)) MB"
echo "  内存压力: ${mem_pressure}%"

if [ $mem_pressure -gt 80 ]; then
    echo "  状态: 🔴 高压力 - 系统可能频繁swap"
elif [ $mem_pressure -gt 60 ]; then
    echo "  状态: 🟡 中等压力 - 需要关注"
else
    echo "  状态: 🟢 压力正常"
fi

# 2. Swap活动分析
echo "2. Swap活动分析:"
swap_in=$(cat /proc/vmstat | grep pswpin | awk '{print $2}')
swap_out=$(cat /proc/vmstat | grep pswpout | awk '{print $2}')

echo "  累计换入: $swap_in 页"
echo "  累计换出: $swap_out 页"

# 实时swap活动
echo "  实时活动监控(10秒):"
old_in=$(cat /proc/vmstat | grep pswpin | awk '{print $2}')
old_out=$(cat /proc/vmstat | grep pswpout | awk '{print $2}')
sleep 10
new_in=$(cat /proc/vmstat | grep pswpin | awk '{print $2}')
new_out=$(cat /proc/vmstat | grep pswpout | awk '{print $2}')

swap_in_rate=$((new_in - old_in))
swap_out_rate=$((new_out - old_out))

echo "  换入速率: $swap_in_rate 页/10秒"
echo "  换出速率: $swap_out_rate 页/10秒"

# 3. 页面回收分析
echo "3. 页面回收统计:"
pgsteal_kswapd=$(cat /proc/vmstat | grep pgsteal_kswapd | awk '{print $2}')
pgsteal_direct=$(cat /proc/vmstat | grep pgsteal_direct | awk '{print $2}')
pgscan_kswapd=$(cat /proc/vmstat | grep pgscan_kswapd | awk '{print $2}')
pgscan_direct=$(cat /proc/vmstat | grep pgscan_direct | awk '{print $2}')

echo "  kswapd回收: $pgsteal_kswapd 页"
echo "  直接回收: $pgsteal_direct 页"
echo "  kswapd扫描: $pgscan_kswapd 页"
echo "  直接扫描: $pgscan_direct 页"

if [ $pgsteal_direct -gt 0 ]; then
    echo "  ⚠️  检测到直接回收，系统内存压力较大"
fi

echo "分析完成!"
EOF

chmod +x swap_pressure_analysis.sh
```

## Swap配置与优化

### Swap空间规划
Swap大小就像保险金额，要根据实际情况来定：

```bash
# Swap大小规划指南
cat > swap_sizing_guide.sh << 'EOF'
#!/bin/bash

echo "=== Swap空间规划指南 ==="

# 获取系统内存
total_mem_kb=$(cat /proc/meminfo | grep MemTotal | awk '{print $2}')
total_mem_gb=$((total_mem_kb / 1024 / 1024))

echo "系统内存: ${total_mem_gb} GB"
echo "Swap规划建议:"

# 传统规划（已过时）
echo "传统规划（不推荐）:"
if [ $total_mem_gb -le 2 ]; then
    echo "  内存 <= 2GB: Swap = 内存 × 2 = $((total_mem_gb * 2)) GB"
elif [ $total_mem_gb -le 8 ]; then
    echo "  内存 2-8GB: Swap = 内存大小 = ${total_mem_gb} GB"
else
    echo "  内存 > 8GB: Swap = 4-8 GB"
fi

# 现代服务器规划（推荐）
echo "现代服务器规划（推荐）:"
if [ $total_mem_gb -le 4 ]; then
    recommended_swap=$((total_mem_gb * 2))
    echo "  小内存服务器: ${recommended_swap} GB (用于应急)"
elif [ $total_mem_gb -le 16 ]; then
    recommended_swap=4
    echo "  中等内存服务器: ${recommended_swap} GB (避免OOM)"
else
    recommended_swap=2
    echo "  大内存服务器: ${recommended_swap} GB (仅防OOM杀进程)"
fi

# 容器环境
echo "容器环境:"
echo "  推荐: 0 GB (让容器编排系统处理)"

# 数据库服务器
echo "数据库服务器:"
echo "  推荐: 1-2 GB (配合swappiness=1)"

echo "当前Swap配置:"
swapon -s
EOF

chmod +x swap_sizing_guide.sh
```

### 多Swap设备配置
多个Swap就像多张信用卡，可以并行使用提高效率：

```bash
# 配置多个Swap设备
cat > setup_multi_swap.sh << 'EOF'
#!/bin/bash

echo "=== 配置多Swap设备 ==="

# 检查可用设备
echo "可用存储设备:"
lsblk | grep -E "disk|part" | grep -v "swap"

# 创建两个Swap文件做演示
echo "创建多个Swap文件:"

# 第一个Swap文件（SSD上，高优先级）
if [ -d /ssd ]; then
    echo "在SSD上创建高优先级Swap..."
    dd if=/dev/zero of=/ssd/swapfile1 bs=1G count=2
    mkswap /ssd/swapfile1
    swapon -p 10 /ssd/swapfile1  # 优先级10
fi

# 第二个Swap文件（HDD上，低优先级）
echo "在HDD上创建低优先级Swap..."
dd if=/dev/zero of=/var/swapfile2 bs=1G count=4
mkswap /var/swapfile2
swapon -p 5 /var/swapfile2  # 优先级5

# 查看Swap优先级
echo "Swap设备优先级:"
cat /proc/swaps

# 永久配置
echo "添加到fstab:"
echo "/ssd/swapfile1 none swap sw,pri=10 0 0" >> /etc/fstab
echo "/var/swapfile2 none swap sw,pri=5 0 0" >> /etc/fstab

echo "多Swap配置完成!"
EOF

chmod +x setup_multi_swap.sh
```

### zswap压缩优化
zswap就像压缩软件，在内存里压缩数据，比真正的swap快多了：

```bash
# 配置zswap压缩
cat > setup_zswap.sh << 'EOF'
#!/bin/bash

echo "=== 配置zswap压缩 ==="

# 检查zswap支持
if [ ! -d /sys/module/zswap ]; then
    echo "内核不支持zswap，需要重新编译内核"
    exit 1
fi

# 启用zswap
echo "启用zswap..."
echo 1 > /sys/module/zswap/parameters/enabled

# 选择压缩算法
echo "可用压缩算法:"
cat /sys/module/zswap/parameters/compressor
echo "设置为lz4（速度快）:"
echo lz4 > /sys/module/zswap/parameters/compressor

# 选择内存池
echo "可用内存池:"
cat /sys/module/zswap/parameters/zpool
echo "设置为z3fold（压缩率好）:"
echo z3fold > /sys/module/zswap/parameters/zpool

# 设置最大池大小（占系统内存比例）
echo "设置zswap最大使用内存20%:"
echo 20 > /sys/module/zswap/parameters/max_pool_percent

# 验证配置
echo "zswap配置:"
echo "  启用状态: $(cat /sys/module/zswap/parameters/enabled)"
echo "  压缩算法: $(cat /sys/module/zswap/parameters/compressor)"
echo "  内存池: $(cat /sys/module/zswap/parameters/zpool)"
echo "  最大比例: $(cat /sys/module/zswap/parameters/max_pool_percent)%"

# 持久化配置
echo "添加到内核启动参数:"
echo "在/etc/default/grub中添加: zswap.enabled=1 zswap.compressor=lz4 zswap.zpool=z3fold"

echo "zswap配置完成!"
EOF

chmod +x setup_zswap.sh
```

## Swap性能调优

### 内核参数优化
```bash
# Swap相关内核参数调优
cat > swap_kernel_tuning.sh << 'EOF'
#!/bin/bash

echo "=== Swap内核参数调优 ==="

# 创建优化配置文件
cat > /etc/sysctl.d/99-swap.conf << 'SYSCTL_EOF'
# Swap基础参数
vm.swappiness = 1                    # 最小化swap使用
vm.vfs_cache_pressure = 100          # 目录项和inode缓存回收压力

# 内存回收参数
vm.dirty_ratio = 15                  # 脏页比例15%触发同步写入
vm.dirty_background_ratio = 5        # 脏页比例5%触发后台写入
vm.dirty_expire_centisecs = 3000     # 脏页30秒后过期
vm.dirty_writeback_centisecs = 500   # 每5秒检查一次脏页

# 内存过量分配
vm.overcommit_memory = 1             # 启用过量分配
vm.overcommit_ratio = 80             # 过量分配比例80%

# OOM杀手调整
vm.panic_on_oom = 0                  # OOM时不panic
vm.oom_kill_allocating_task = 0      # 杀死最大内存消耗进程

# 页面分配失败处理
vm.min_free_kbytes = 65536           # 保留64MB空闲内存
vm.lowmem_reserve_ratio = 256        # 低内存区域保留比例
SYSCTL_EOF

# 应用配置
echo "应用Swap优化参数..."
sysctl -p /etc/sysctl.d/99-swap.conf

# 验证配置
echo "当前关键参数:"
echo "  swappiness: $(cat /proc/sys/vm/swappiness)"
echo "  vfs_cache_pressure: $(cat /proc/sys/vm/vfs_cache_pressure)"
echo "  dirty_ratio: $(cat /proc/sys/vm/dirty_ratio)"
echo "  overcommit_memory: $(cat /proc/sys/vm/overcommit_memory)"

echo "Swap内核参数调优完成!"
EOF

chmod +x swap_kernel_tuning.sh
```

### 应用级Swap优化
```bash
# 应用程序Swap优化
cat > app_swap_optimize.sh << 'EOF'
#!/bin/bash

echo "=== 应用程序Swap优化 ==="

# 1. 数据库优化
echo "1. 数据库Swap优化:"

# MySQL优化
if systemctl is-active --quiet mysqld || systemctl is-active --quiet mysql; then
    echo "  MySQL优化建议:"
    echo "    - 设置swappiness=1"
    echo "    - 调整innodb_buffer_pool_size为物理内存的70-80%"
    echo "    - 启用innodb_flush_method=O_DIRECT"
    
    # 检查MySQL配置
    mysql_mem=$(ps aux | grep mysqld | grep -v grep | awk '{sum+=$6} END {print sum/1024}')
    if [ "$mysql_mem" != "" ]; then
        echo "    当前MySQL内存使用: ${mysql_mem} MB"
    fi
fi

# PostgreSQL优化
if systemctl is-active --quiet postgresql; then
    echo "  PostgreSQL优化建议:"
    echo "    - 设置shared_buffers为物理内存的25%"
    echo "    - 调整effective_cache_size为物理内存的75%"
    echo "    - 避免work_mem设置过大"
fi

# 2. Web服务器优化
echo "2. Web服务器Swap优化:"

# Nginx优化
if systemctl is-active --quiet nginx; then
    echo "  Nginx通常内存占用较小，主要优化worker_processes和connections"
fi

# Apache优化
if systemctl is-active --quiet apache2 || systemctl is-active --quiet httpd; then
    echo "  Apache优化："
    echo "    - 使用worker或event MPM"
    echo "    - 限制MaxRequestWorkers避免内存耗尽"
fi

# 3. Java应用优化
echo "3. Java应用Swap优化:"
java_pids=$(pgrep java)
if [ "$java_pids" != "" ]; then
    echo "  检测到Java进程，优化建议："
    echo "    - 设置合适的-Xmx和-Xms"
    echo "    - 使用-XX:+AlwaysPreTouch预先分配内存"
    echo "    - 考虑使用-XX:+UseLargePages"
    
    for pid in $java_pids; do
        heap_size=$(jstat -gc $pid 2>/dev/null | tail -1 | awk '{print ($3+$4+$6+$8)/1024}')
        if [ "$heap_size" != "" ]; then
            echo "    Java进程$pid堆使用: ${heap_size} MB"
        fi
    done
fi

# 4. 容器优化
echo "4. 容器Swap优化:"
if command -v docker >/dev/null; then
    echo "  Docker容器建议："
    echo "    - 设置内存限制: --memory=2g"
    echo "    - 禁用swap: --memory-swap=2g (等于memory)"
    echo "    - 对于重要容器: --oom-kill-disable"
fi

echo "应用程序Swap优化建议完成!"
EOF

chmod +x app_swap_optimize.sh
```

## Swap故障排查

### 常见Swap问题诊断
```bash
# Swap问题诊断工具
cat > swap_troubleshooting.sh << 'EOF'
#!/bin/bash

echo "=== Swap故障诊断 ==="

# 1. 检查Swap基本状态
echo "1. Swap基本状态检查:"
swap_total=$(cat /proc/meminfo | grep SwapTotal | awk '{print $2}')
swap_free=$(cat /proc/meminfo | grep SwapFree | awk '{print $2}')
swap_cached=$(cat /proc/meminfo | grep SwapCached | awk '{print $2}')

if [ $swap_total -eq 0 ]; then
    echo "  ❌ 未配置Swap空间"
else
    swap_used=$((swap_total - swap_free))
    swap_usage=$((swap_used * 100 / swap_total))
    echo "  Swap总大小: $((swap_total/1024)) MB"
    echo "  Swap已使用: $((swap_used/1024)) MB (${swap_usage}%)"
    echo "  Swap缓存: $((swap_cached/1024)) MB"
    
    if [ $swap_usage -gt 50 ]; then
        echo "  ⚠️  Swap使用率过高"
    elif [ $swap_usage -gt 20 ]; then
        echo "  🟡 Swap使用率偏高，需要关注"
    else
        echo "  ✅ Swap使用率正常"
    fi
fi

# 2. 检查内存压力
echo "2. 内存压力检查:"
mem_total=$(cat /proc/meminfo | grep MemTotal | awk '{print $2}')
mem_avail=$(cat /proc/meminfo | grep MemAvailable | awk '{print $2}')
mem_pressure=$((100 - mem_avail * 100 / mem_total))

echo "  内存总量: $((mem_total/1024)) MB"
echo "  可用内存: $((mem_avail/1024)) MB"
echo "  内存压力: ${mem_pressure}%"

if [ $mem_pressure -gt 85 ]; then
    echo "  🔴 内存压力严重，系统可能频繁swap"
elif [ $mem_pressure -gt 70 ]; then
    echo "  🟡 内存压力较高，可能触发swap"
else
    echo "  ✅ 内存压力正常"
fi

# 3. 检查Swap活动
echo "3. Swap活动检查:"
echo "  检测Swap I/O活动(5秒)..."
old_in=$(cat /proc/vmstat | grep pswpin | awk '{print $2}')
old_out=$(cat /proc/vmstat | grep pswpout | awk '{print $2}')
sleep 5
new_in=$(cat /proc/vmstat | grep pswpin | awk '{print $2}')
new_out=$(cat /proc/vmstat | grep pswpout | awk '{print $2}')

swap_in_rate=$((new_in - old_in))
swap_out_rate=$((new_out - old_out))

echo "  换入活动: $swap_in_rate 页/5秒"
echo "  换出活动: $swap_out_rate 页/5秒"

if [ $swap_in_rate -gt 10 ] || [ $swap_out_rate -gt 10 ]; then
    echo "  ⚠️  检测到频繁的Swap活动"
fi

# 4. 检查Swap设备性能
echo "4. Swap设备性能检查:"
while read device type size used priority; do
    if [ "$device" != "Filename" ]; then
        echo "  设备: $device"
        echo "    类型: $type"
        echo "    大小: $((size/1024)) MB"
        echo "    使用: $((used/1024)) MB"
        echo "    优先级: $priority"
        
        # 如果是文件，检查所在文件系统
        if [ "$type" = "file" ]; then
            fs_type=$(df -T $device | tail -1 | awk '{print $2}')
            echo "    文件系统: $fs_type"
        fi
    fi
done < /proc/swaps

# 5. 找出Swap使用大户
echo "5. Swap使用大户分析:"
echo "  Swap使用TOP 10进程:"
declare -A swap_usage
for pid in $(ps -eo pid --no-headers); do
    if [ -f /proc/$pid/smaps ]; then
        swap=$(grep -i "^Swap:" /proc/$pid/smaps 2>/dev/null | awk '{sum+=$2} END {print sum+0}')
        if [ $swap -gt 1024 ]; then  # 大于1MB
            comm=$(cat /proc/$pid/comm 2>/dev/null || echo "unknown")
            swap_usage["$pid"]="$swap $comm"
        fi
    fi
done

# 输出排序结果
for pid in "${!swap_usage[@]}"; do
    echo "${swap_usage[$pid]} $pid"
done | sort -nr | head -10 | while read swap comm pid; do
    echo "    $comm (PID $pid): $((swap/1024)) MB"
done

echo "诊断完成!"
EOF

chmod +x swap_troubleshooting.sh
```

### Swap性能问题解决
```bash
# Swap性能问题解决方案
cat > swap_performance_fix.sh << 'EOF'
#!/bin/bash

echo "=== Swap性能问题解决方案 ==="

# 1. 检查问题严重程度
swap_total=$(cat /proc/meminfo | grep SwapTotal | awk '{print $2}')
swap_free=$(cat /proc/meminfo | grep SwapFree | awk '{print $2}')

if [ $swap_total -eq 0 ]; then
    echo "未配置Swap，无需处理"
    exit 0
fi

swap_used=$((swap_total - swap_free))
swap_usage=$((swap_used * 100 / swap_total))

echo "当前Swap使用率: ${swap_usage}%"

# 2. 紧急处理措施
if [ $swap_usage -gt 80 ]; then
    echo "🚨 Swap使用率过高，执行紧急处理:"
    
    echo "  正在清理页缓存..."
    sync
    echo 1 > /proc/sys/vm/drop_caches
    
    echo "  正在重启高内存消耗服务..."
    # 识别可重启的服务
    for service in nginx apache2 httpd; do
        if systemctl is-active --quiet $service; then
            echo "    重启 $service"
            systemctl restart $service
        fi
    done
    
    echo "  降低swappiness值..."
    echo 1 > /proc/sys/vm/swappiness
fi

# 3. 中期优化措施
echo "🔧 中期优化措施:"

# 分析内存使用
echo "  分析内存使用模式..."
ps aux --sort=-%mem | head -11 | tail -10 | while read line; do
    pid=$(echo $line | awk '{print $2}')
    mem_percent=$(echo $line | awk '{print $4}')
    comm=$(echo $line | awk '{print $11}')
    
    if (( $(echo "$mem_percent > 5" | bc -l) )); then
        echo "    高内存进程: $comm (PID $pid) - ${mem_percent}%"
        
        # 检查进程是否可以优化
        case $comm in
            java|mysqld|postgres)
                echo "      建议: 优化 $comm 的内存配置"
                ;;
            chrome|firefox)
                echo "      建议: 重启浏览器释放内存"
                ;;
        esac
    fi
done

# 4. 长期解决方案
echo "📋 长期解决方案建议:"

mem_total=$(cat /proc/meminfo | grep MemTotal | awk '{print $2}')
mem_gb=$((mem_total / 1024 / 1024))

echo "  硬件方案:"
if [ $mem_gb -lt 4 ]; then
    echo "    - 考虑升级内存到至少8GB"
elif [ $mem_gb -lt 8 ]; then
    echo "    - 考虑升级内存到16GB"
else
    echo "    - 内存容量充足，重点优化应用配置"
fi

echo "  软件优化:"
echo "    - 优化应用程序内存使用"
echo "    - 使用更高效的缓存策略"
echo "    - 考虑使用zswap压缩技术"
echo "    - 配置合适的swappiness值"

# 5. 监控建议
echo "📊 监控建议:"
cat > /usr/local/bin/swap_alert.sh << 'ALERT_EOF'
#!/bin/bash
swap_usage=$(free | grep Swap | awk '{print int($3*100/$2)}')
if [ $swap_usage -gt 50 ]; then
    echo "Swap usage is ${swap_usage}%" | logger -t swap_alert
    # 这里可以添加邮件或钉钉通知
fi
ALERT_EOF

chmod +x /usr/local/bin/swap_alert.sh
echo "    - 已创建Swap监控脚本: /usr/local/bin/swap_alert.sh"
echo "    - 建议添加到crontab: */5 * * * * /usr/local/bin/swap_alert.sh"

echo "性能问题解决方案配置完成!"
EOF

chmod +x swap_performance_fix.sh
```

## 生产环境最佳实践

### Swap配置最佳实践
```bash
# 生产环境Swap最佳实践
cat > swap_best_practices.sh << 'EOF'
#!/bin/bash

echo "=== Swap配置最佳实践 ==="

# 获取系统信息
total_mem_gb=$(free -g | grep Mem | awk '{print $2}')
server_type=""

# 检测服务器类型
if systemctl is-active --quiet mysqld || systemctl is-active --quiet postgresql; then
    server_type="database"
elif systemctl is-active --quiet nginx || systemctl is-active --quiet apache2; then
    server_type="web"
elif docker info >/dev/null 2>&1; then
    server_type="container"
else
    server_type="general"
fi

echo "检测到服务器类型: $server_type"
echo "系统内存: ${total_mem_gb} GB"

# 根据服务器类型给出建议
case $server_type in
    "database")
        echo "数据库服务器最佳实践:"
        echo "  - Swap大小: 1-2GB (仅防OOM)"
        echo "  - swappiness: 1"
        echo "  - 配置数据库内存池为物理内存的70-80%"
        recommended_swap=2
        recommended_swappiness=1
        ;;
    "web")
        echo "Web服务器最佳实践:"
        echo "  - Swap大小: 2-4GB"
        echo "  - swappiness: 10"
        echo "  - 配置适当的worker进程数"
        recommended_swap=4
        recommended_swappiness=10
        ;;
    "container")
        echo "容器服务器最佳实践:"
        echo "  - Swap大小: 0-2GB (让调度器处理)"
        echo "  - swappiness: 1"
        echo "  - 容器内禁用swap"
        recommended_swap=0
        recommended_swappiness=1
        ;;
    *)
        echo "通用服务器最佳实践:"
        if [ $total_mem_gb -le 4 ]; then
            recommended_swap=4
        elif [ $total_mem_gb -le 16 ]; then
            recommended_swap=4
        else
            recommended_swap=2
        fi
        recommended_swappiness=10
        ;;
esac

# 执行配置
echo "应用推荐配置:"

# 1. 配置swappiness
current_swappiness=$(cat /proc/sys/vm/swappiness)
if [ $current_swappiness -ne $recommended_swappiness ]; then
    echo "  设置swappiness: $current_swappiness -> $recommended_swappiness"
    echo $recommended_swappiness > /proc/sys/vm/swappiness
    
    # 永久配置
    if ! grep -q "vm.swappiness" /etc/sysctl.conf; then
        echo "vm.swappiness = $recommended_swappiness" >> /etc/sysctl.conf
    else
        sed -i "s/vm.swappiness.*/vm.swappiness = $recommended_swappiness/" /etc/sysctl.conf
    fi
fi

# 2. 配置Swap大小
current_swap_gb=$(free -g | grep Swap | awk '{print $2}')
if [ $recommended_swap -eq 0 ]; then
    if [ $current_swap_gb -gt 0 ]; then
        echo "  建议: 禁用Swap (当前: ${current_swap_gb}GB)"
        echo "    执行: swapoff -a && sed -i '/swap/d' /etc/fstab"
    fi
else
    if [ $current_swap_gb -lt $recommended_swap ]; then
        echo "  建议: 增加Swap到${recommended_swap}GB (当前: ${current_swap_gb}GB)"
        need_swap=$((recommended_swap - current_swap_gb))
        echo "    需要添加: ${need_swap}GB"
        echo "    执行: dd if=/dev/zero of=/swapfile bs=1G count=$need_swap"
        echo "          mkswap /swapfile && swapon /swapfile"
    elif [ $current_swap_gb -gt $((recommended_swap + 2)) ]; then
        echo "  建议: 减少Swap大小 (当前: ${current_swap_gb}GB, 推荐: ${recommended_swap}GB)"
    else
        echo "  ✅ Swap大小合适 (${current_swap_gb}GB)"
    fi
fi

# 3. 其他优化参数
echo "  应用其他优化参数..."
cat > /etc/sysctl.d/99-swap-optimized.conf << 'OPT_EOF'
# Swap优化参数
vm.swappiness = SWAPPINESS_VALUE
vm.vfs_cache_pressure = 100
vm.dirty_ratio = 15
vm.dirty_background_ratio = 5
vm.min_free_kbytes = 65536
OPT_EOF

sed -i "s/SWAPPINESS_VALUE/$recommended_swappiness/" /etc/sysctl.d/99-swap-optimized.conf
sysctl -p /etc/sysctl.d/99-swap-optimized.conf

echo "最佳实践配置完成!"
EOF

chmod +x swap_best_practices.sh
```

### Swap监控告警系统
```bash
# 完整的Swap监控告警系统
cat > swap_monitoring_system.sh << 'EOF'
#!/bin/bash

echo "=== 部署Swap监控告警系统 ==="

# 1. 创建监控脚本
cat > /usr/local/bin/swap_monitor_daemon.sh << 'MONITOR_EOF'
#!/bin/bash

# 配置告警阈值
SWAP_WARNING_THRESHOLD=30
SWAP_CRITICAL_THRESHOLD=60
MEMORY_WARNING_THRESHOLD=80
LOG_FILE="/var/log/swap_monitor.log"
ALERT_SENT_FILE="/tmp/swap_alert_sent"

# 日志函数
log_message() {
    echo "$(date '+%Y-%m-%d %H:%M:%S') - $1" >> $LOG_FILE
}

# 发送告警函数（这里只是记录，实际可以集成邮件、钉钉等）
send_alert() {
    local level=$1
    local message=$2
    log_message "[$level] $message"
    echo "[$level] $message"
    
    # 防止重复告警
    if [ ! -f "$ALERT_SENT_FILE" ] || [ $(($(date +%s) - $(cat $ALERT_SENT_FILE 2>/dev/null || echo 0))) -gt 1800 ]; then
        echo $(date +%s) > $ALERT_SENT_FILE
        # 这里可以添加实际的告警通知代码
        # 例如: curl -X POST "webhook_url" -d "text=$message"
    fi
}

# 主监控逻辑
while true; do
    # 获取Swap使用率
    swap_total=$(cat /proc/meminfo | grep SwapTotal | awk '{print $2}')
    swap_free=$(cat /proc/meminfo | grep SwapFree | awk '{print $2}')
    
    if [ $swap_total -gt 0 ]; then
        swap_used=$((swap_total - swap_free))
        swap_usage=$((swap_used * 100 / swap_total))
        
        # 获取内存使用率
        mem_total=$(cat /proc/meminfo | grep MemTotal | awk '{print $2}')
        mem_avail=$(cat /proc/meminfo | grep MemAvailable | awk '{print $2}')
        mem_usage=$((100 - mem_avail * 100 / mem_total))
        
        # 检查Swap使用率
        if [ $swap_usage -ge $SWAP_CRITICAL_THRESHOLD ]; then
            send_alert "CRITICAL" "Swap使用率达到 ${swap_usage}%，内存使用率 ${mem_usage}%"
        elif [ $swap_usage -ge $SWAP_WARNING_THRESHOLD ]; then
            send_alert "WARNING" "Swap使用率达到 ${swap_usage}%，内存使用率 ${mem_usage}%"
        fi
        
        # 检查内存使用率
        if [ $mem_usage -ge $MEMORY_WARNING_THRESHOLD ]; then
            send_alert "WARNING" "内存使用率达到 ${mem_usage}%，Swap使用率 ${swap_usage}%"
        fi
        
        # 记录正常状态
        log_message "INFO Swap: ${swap_usage}%, Memory: ${mem_usage}%"
    fi
    
    sleep 60  # 每分钟检查一次
done
MONITOR_EOF

chmod +x /usr/local/bin/swap_monitor_daemon.sh

# 2. 创建systemd服务
cat > /etc/systemd/system/swap-monitor.service << 'SERVICE_EOF'
[Unit]
Description=Swap Monitor Daemon
After=multi-user.target

[Service]
Type=simple
ExecStart=/usr/local/bin/swap_monitor_daemon.sh
Restart=on-failure
RestartSec=30
User=root
StandardOutput=journal
StandardError=journal

[Install]
WantedBy=multi-user.target
SERVICE_EOF

# 3. 创建日志轮转配置
cat > /etc/logrotate.d/swap-monitor << 'LOGROTATE_EOF'
/var/log/swap_monitor.log {
    daily
    rotate 7
    compress
    delaycompress
    missingok
    notifempty
    create 644 root root
}
LOGROTATE_EOF

# 4. 创建检查报告脚本
cat > /usr/local/bin/swap_report.sh << 'REPORT_EOF'
#!/bin/bash

echo "=== Swap监控报告 ==="
echo "生成时间: $(date)"
echo

# 当前状态
swap_total=$(cat /proc/meminfo | grep SwapTotal | awk '{print $2}')
swap_free=$(cat /proc/meminfo | grep SwapFree | awk '{print $2}')
mem_total=$(cat /proc/meminfo | grep MemTotal | awk '{print $2}')
mem_avail=$(cat /proc/meminfo | grep MemAvailable | awk '{print $2}')

if [ $swap_total -gt 0 ]; then
    swap_used=$((swap_total - swap_free))
    swap_usage=$((swap_used * 100 / swap_total))
else
    swap_usage=0
fi

mem_usage=$((100 - mem_avail * 100 / mem_total))

echo "当前状态:"
echo "  内存使用率: ${mem_usage}%"
echo "  Swap使用率: ${swap_usage}%"
echo

# 24小时统计
echo "24小时告警统计:"
if [ -f /var/log/swap_monitor.log ]; then
    yesterday=$(date -d "1 day ago" '+%Y-%m-%d')
    today=$(date '+%Y-%m-%d')
    
    warning_count=$(grep -E "${yesterday}|${today}" /var/log/swap_monitor.log | grep -c "WARNING")
    critical_count=$(grep -E "${yesterday}|${today}" /var/log/swap_monitor.log | grep -c "CRITICAL")
    
    echo "  警告次数: $warning_count"
    echo "  严重告警次数: $critical_count"
    
    if [ $critical_count -gt 0 ]; then
        echo "  最近严重告警:"
        grep -E "${yesterday}|${today}" /var/log/swap_monitor.log | grep "CRITICAL" | tail -3
    fi
else
    echo "  无监控日志"
fi

echo
echo "TOP 5 Swap使用进程:"
for pid in $(ps -eo pid --no-headers | head -50); do
    if [ -f /proc/$pid/smaps ]; then
        swap=$(grep -i "^Swap:" /proc/$pid/smaps 2>/dev/null | awk '{sum+=$2} END {print sum+0}')
        if [ $swap -gt 1024 ]; then
            comm=$(cat /proc/$pid/comm 2>/dev/null || echo "unknown")
            echo "$swap $pid $comm"
        fi
    fi
done | sort -nr | head -5 | while read swap pid comm; do
    echo "  $comm (PID $pid): $((swap/1024)) MB"
done
REPORT_EOF

chmod +x /usr/local/bin/swap_report.sh

# 5. 启用服务
echo "启用Swap监控服务..."
systemctl daemon-reload
systemctl enable swap-monitor.service
systemctl start swap-monitor.service

# 6. 添加定期报告
echo "添加定期报告到crontab..."
(crontab -l 2>/dev/null; echo "0 9 * * * /usr/local/bin/swap_report.sh > /tmp/daily_swap_report.txt") | crontab -

echo "Swap监控告警系统部署完成!"
echo "服务状态: $(systemctl is-active swap-monitor.service)"
echo "查看实时日志: journalctl -u swap-monitor.service -f"
echo "查看监控报告: /usr/local/bin/swap_report.sh"
EOF

chmod +x swap_monitoring_system.sh
```

## 总结

Swap机制就像金融系统：
- **适度使用**：像信用卡一样，救急可以，常用危险
- **合理规划**：根据服务类型和内存大小制定策略
- **持续监控**：盯紧使用率，避免"资不抵债"
- **优化先行**：应用优化比Swap优化更重要

Swap优化的黄金原则：
1. **预防胜于治疗**：优化应用内存使用比优化Swap更有效
2. **监控是关键**：早发现早处理，避免系统卡死
3. **配置因地制宜**：数据库、Web、容器服务器策略不同
4. **性能测试验证**：任何调整都要测试验证效果

记住：最好的Swap就是不用Swap！让系统有足够内存才是王道。

下次咱们聊容器技术，那可是现代运维的必备技能！
