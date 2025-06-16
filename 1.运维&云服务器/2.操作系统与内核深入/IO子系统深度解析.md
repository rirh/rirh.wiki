# I/O子系统深度解析

> "I/O就像城市交通，CPU再快，硬盘不给力，整个系统就得堵车。运维工程师就是交通警察，得把这条路疏通了。" —— 运维界郭德纲

## I/O基础架构

### I/O层次结构
I/O子系统就像一个快递公司，从下单到收货，每一层都有自己的职责：

```bash
# 查看存储设备层次
lsblk -t
lscsi

# 查看I/O调度器
cat /sys/block/sda/queue/scheduler
# [mq-deadline] kyber bfq none

# 查看块设备信息
cat /proc/partitions
fdisk -l
```

### I/O栈解析
```bash
# VFS层：虚拟文件系统，统一接口
echo "VFS: 所有文件系统的统一入口"

# 文件系统层：ext4, xfs, btrfs等
df -T  # 查看文件系统类型

# 块层：处理块设备I/O请求
cat /proc/diskstats

# 设备驱动层：硬件抽象
lsmod | grep -E "scsi|nvme|ahci"

# 硬件层：真正的存储设备
lshw -class storage
```

### I/O模式对比
```bash
# 同步阻塞I/O：最简单，性能最差
# 就像排队买票，一个一个来

# 同步非阻塞I/O：轮询检查，CPU浪费
# 就像不停问"好了吗？好了吗？"

# I/O多路复用：select/poll/epoll
# 就像一个服务员看多张桌子

# 异步I/O：真正的并发
# 就像点外卖，做好了自然通知你

# 查看进程I/O模式
strace -e trace=read,write,poll,epoll_wait your_program
```

## 文件系统I/O

### VFS虚拟文件系统
VFS就像万能插座，什么设备都能插：

```bash
# 查看VFS统计
cat /proc/sys/fs/file-nr
# 当前打开文件数 / 0 / 系统最大文件数

# 查看文件句柄限制
ulimit -n
cat /proc/sys/fs/file-max

# 调整文件句柄限制
echo "* soft nofile 65536" >> /etc/security/limits.conf
echo "* hard nofile 65536" >> /etc/security/limits.conf
```

### 页缓存机制
页缓存就像图书馆，经常用的书放在手边：

```bash
# 查看页缓存使用
cat /proc/meminfo | grep -E "Cached|Buffers"

# 手动清理缓存（慎用！）
echo 1 > /proc/sys/vm/drop_caches  # 清理页缓存
echo 2 > /proc/sys/vm/drop_caches  # 清理目录项和inode缓存
echo 3 > /proc/sys/vm/drop_caches  # 全部清理

# 监控缓存命中率
cat /proc/vmstat | grep -E "pgfault|pgmajfault"
```

### 目录项缓存(dentry)
```bash
# 查看dentry缓存
cat /proc/sys/fs/dentry-state

# 调整dentry缓存
echo 100000 > /proc/sys/fs/dentry-state

# 监控dentry效果
slabtop | grep dentry
```

## 块设备I/O

### I/O调度器详解
I/O调度器就像机场地勤，决定飞机起降顺序：

```bash
# 查看可用调度器
cat /sys/block/sda/queue/scheduler

# mq-deadline：多队列截止时间调度器
echo mq-deadline > /sys/block/sda/queue/scheduler

# kyber：低延迟调度器，适合SSD
echo kyber > /sys/block/sda/queue/scheduler

# bfq：完全公平队列，适合桌面环境
echo bfq > /sys/block/sda/queue/scheduler

# none：无调度器，直接下发（NVMe常用）
echo none > /sys/block/sda/queue/scheduler
```

### I/O队列深度调优
队列深度就像餐厅座位数，太少排队，太多浪费：

```bash
# 查看队列深度
cat /sys/block/sda/queue/nr_requests

# 调整队列深度
echo 256 > /sys/block/sda/queue/nr_requests

# NVMe队列调优
echo 1024 > /sys/block/nvme0n1/queue/nr_requests

# 查看设备队列状态
cat /proc/diskstats
```

### 块设备参数优化
```bash
# 查看块设备参数
cat /sys/block/sda/queue/read_ahead_kb
cat /sys/block/sda/queue/max_sectors_kb

# 调整预读参数
echo 4096 > /sys/block/sda/queue/read_ahead_kb

# 调整最大扇区数
echo 1024 > /sys/block/sda/queue/max_sectors_kb

# 禁用不必要的功能
echo 0 > /sys/block/sda/queue/add_random  # 禁用随机数生成
echo 0 > /sys/block/sda/queue/rotational  # 标记为非旋转设备(SSD)
```

## I/O性能监控

### 核心监控指标
```bash
# 创建I/O监控脚本
cat > io_monitor.sh << 'EOF'
#!/bin/bash

while true; do
    echo "=== $(date) ==="
    
    # I/O使用率和等待时间
    echo "I/O统计:"
    iostat -x 1 1 | tail -n +4
    
    # 进程I/O排行
    echo "进程I/O TOP 10:"
    iotop -b -n 1 -o | head -20
    
    # I/O等待进程
    echo "I/O等待进程:"
    ps aux | awk '$8 ~ /D/ {print $0}'
    
    # 磁盘使用率
    echo "磁盘空间:"
    df -h | grep -v tmpfs
    
    # inode使用率
    echo "inode使用率:"
    df -i | grep -v tmpfs | awk 'NR>1 && $5+0 > 80 {print $0}'
    
    echo "===================="
    sleep 10
done
EOF

chmod +x io_monitor.sh
```

### 详细I/O分析
```bash
# 使用blktrace跟踪块设备I/O
blktrace -d /dev/sda -o - | blkparse -i -

# 分析I/O模式
blktrace -d /dev/sda &
# 运行你的程序
kill %1
blkparse sda.blktrace.0

# 使用perf分析I/O热点
perf record -e block:* your_program
perf report

# 查看进程I/O详情
cat /proc/PID/io
```

## 存储设备优化

### SSD优化策略
SSD就像跑车，得按跑车的方式保养：

```bash
# SSD专用优化
cat > ssd_optimize.sh << 'EOF'
#!/bin/bash

DEVICE="sda"  # 修改为你的SSD设备

# 启用TRIM支持
echo 1 > /sys/block/$DEVICE/queue/discard_max_bytes
fstrim /  # 手动TRIM

# 调整调度器
echo none > /sys/block/$DEVICE/queue/scheduler

# 禁用磁盘随机数生成
echo 0 > /sys/block/$DEVICE/queue/add_random

# 标记为非旋转设备
echo 0 > /sys/block/$DEVICE/queue/rotational

# 调整预读
echo 256 > /sys/block/$DEVICE/queue/read_ahead_kb

# 文件系统挂载优化
# /etc/fstab添加: noatime,discard,relatime
echo "在/etc/fstab中添加SSD优化选项"
EOF

chmod +x ssd_optimize.sh
```

### 机械硬盘优化
机械硬盘就像老爷车，得悠着点开：

```bash
# HDD专用优化
cat > hdd_optimize.sh << 'EOF'
#!/bin/bash

DEVICE="sdb"  # 修改为你的HDD设备

# 使用deadline调度器
echo mq-deadline > /sys/block/$DEVICE/queue/scheduler

# 增加预读
echo 8192 > /sys/block/$DEVICE/queue/read_ahead_kb

# 标记为旋转设备
echo 1 > /sys/block/$DEVICE/queue/rotational

# 启用随机数生成
echo 1 > /sys/block/$DEVICE/queue/add_random

# 调整队列深度
echo 128 > /sys/block/$DEVICE/queue/nr_requests
EOF

chmod +x hdd_optimize.sh
```

### NVMe特殊优化
NVMe就像火箭，要释放全部潜能：

```bash
# NVMe优化
cat > nvme_optimize.sh << 'EOF'
#!/bin/bash

DEVICE="nvme0n1"

# 无调度器，直接下发
echo none > /sys/block/$DEVICE/queue/scheduler

# 大队列深度
echo 1024 > /sys/block/$DEVICE/queue/nr_requests

# 大预读
echo 1024 > /sys/block/$DEVICE/queue/read_ahead_kb

# 多队列设置
echo 4 > /sys/block/$DEVICE/queue/nr_hw_queues

# 轮询模式（低延迟）
echo 1 > /sys/block/$DEVICE/queue/io_poll
EOF

chmod +x nvme_optimize.sh
```

## 文件系统调优

### ext4文件系统
ext4就像老司机，稳重可靠：

```bash
# ext4挂载优化
mount -o noatime,data=writeback,barrier=0,commit=60 /dev/sda1 /mnt

# 调整ext4参数
tune2fs -o journal_data_writeback /dev/sda1
tune2fs -c 0 -i 0 /dev/sda1  # 禁用自动检查

# 查看ext4统计
cat /proc/fs/ext4/sda1/mb_groups
```

### XFS文件系统
XFS就像赛车手，追求极致性能：

```bash
# XFS挂载优化
mount -o noatime,largeio,inode64,swalloc /dev/sda1 /mnt

# XFS性能调优
echo 0 > /proc/sys/fs/xfs/stats_clear  # 清理统计
cat /proc/fs/xfs/stat  # 查看统计

# XFS碎片整理
xfs_fsr /mnt
```

### Btrfs文件系统
Btrfs就像变形金刚，功能多但要小心：

```bash
# Btrfs挂载优化
mount -o noatime,compress=lzo,space_cache=v2 /dev/sda1 /mnt

# Btrfs维护
btrfs filesystem balance /mnt
btrfs scrub start /mnt

# 压缩和去重
btrfs filesystem defragment -r -v -czstd /mnt
```

## 高级I/O技术

### 异步I/O (AIO)
异步I/O就像外卖，点了就不用管，做好了自然送来：

```bash
# 查看AIO支持
cat /proc/sys/fs/aio-max-nr
cat /proc/sys/fs/aio-nr

# 调整AIO限制
echo 1048576 > /proc/sys/fs/aio-max-nr

# 测试AIO性能
fio --name=aio-test --ioengine=libaio --rw=randread \
    --bs=4k --size=1G --numjobs=4 --iodepth=32 \
    --filename=/dev/sda --direct=1
```

### 内存映射I/O (mmap)
mmap就像把文件当内存用，直接访问：

```bash
# 查看内存映射
cat /proc/PID/maps | grep -v "00000000-00000000"

# 调整mmap参数
echo 65536 > /proc/sys/vm/max_map_count

# 测试mmap性能
dd if=/dev/zero of=/tmp/testfile bs=1M count=1024
time cat /tmp/testfile > /dev/null  # 测试传统I/O
# 与mmap方式对比
```

### Direct I/O
Direct I/O就像走VIP通道，绕过缓存直达：

```bash
# 测试Direct I/O
dd if=/dev/zero of=/tmp/test bs=1M count=1024 oflag=direct

# 数据库通常使用Direct I/O
# MySQL: innodb_flush_method = O_DIRECT
# PostgreSQL: wal_sync_method = fdatasync
```

## 网络I/O优化

### 网络I/O模型
```bash
# epoll模型优化
echo 1048576 > /proc/sys/fs/epoll/max_user_watches

# TCP缓冲区调整
echo 16777216 > /proc/sys/net/core/rmem_max
echo 16777216 > /proc/sys/net/core/wmem_max

# 网络队列调整
echo 5000 > /proc/sys/net/core/netdev_max_backlog
```

### 零拷贝技术
零拷贝就像传送门，数据直接瞬移：

```bash
# 启用sendfile
# Nginx配置
echo "sendfile on;" >> /etc/nginx/nginx.conf

# Apache配置
echo "EnableSendfile on" >> /etc/apache2/apache2.conf

# 测试零拷贝效果
strace -e sendfile nginx_worker_process
```

## I/O故障排查

### 常见I/O问题
```bash
# 1. I/O等待过高
iostat -x 1 5 | awk '$10 > 80 {print "高I/O等待:", $1, $10"%"}'

# 2. 磁盘满了
df -h | awk '$5+0 > 90 {print "磁盘空间不足:", $0}'

# 3. inode耗尽
df -i | awk '$5+0 > 90 {print "inode不足:", $0}'

# 4. 进程卡在I/O
ps aux | awk '$8 ~ /D/ {print "不可中断睡眠:", $0}'
```

### I/O性能分析工具
```bash
# iotop：查看进程I/O
iotop -o -d 1

# iostat：查看设备I/O统计
iostat -x 1 5

# fio：I/O性能测试
fio --name=random-read --ioengine=libaio --rw=randread \
    --bs=4k --size=1G --numjobs=1 --iodepth=1 \
    --filename=/dev/sda --direct=1 --runtime=60

# blktrace：块设备I/O跟踪
blktrace -d /dev/sda -o - | blkparse -i -
```

### 存储性能基准测试
```bash
# 创建综合I/O测试脚本
cat > io_benchmark.sh << 'EOF'
#!/bin/bash

DEVICE="/dev/sda"
TESTFILE="/tmp/iotest"

echo "=== I/O性能基准测试 ==="

# 顺序读写测试
echo "1. 顺序写测试:"
fio --name=seq-write --ioengine=libaio --rw=write \
    --bs=1M --size=1G --numjobs=1 --iodepth=1 \
    --filename=$TESTFILE --direct=1

echo "2. 顺序读测试:"
fio --name=seq-read --ioengine=libaio --rw=read \
    --bs=1M --size=1G --numjobs=1 --iodepth=1 \
    --filename=$TESTFILE --direct=1

# 随机读写测试
echo "3. 随机写测试:"
fio --name=rand-write --ioengine=libaio --rw=randwrite \
    --bs=4k --size=1G --numjobs=4 --iodepth=32 \
    --filename=$TESTFILE --direct=1 --runtime=60

echo "4. 随机读测试:"
fio --name=rand-read --ioengine=libaio --rw=randread \
    --bs=4k --size=1G --numjobs=4 --iodepth=32 \
    --filename=$TESTFILE --direct=1 --runtime=60

# 清理测试文件
rm -f $TESTFILE

echo "测试完成!"
EOF

chmod +x io_benchmark.sh
```

## 生产环境最佳实践

### I/O优化检查清单
```bash
cat > io_checklist.sh << 'EOF'
#!/bin/bash

echo "=== I/O优化检查清单 ==="

# 1. 检查磁盘空间
echo "1. 磁盘空间检查:"
df -h | awk 'NR>1 && $5+0 > 80 {print "警告: " $0}'

# 2. 检查inode使用
echo "2. inode使用检查:"
df -i | awk 'NR>1 && $5+0 > 80 {print "警告: " $0}'

# 3. 检查I/O调度器
echo "3. I/O调度器检查:"
for disk in $(lsblk -nd -o NAME); do
    scheduler=$(cat /sys/block/$disk/queue/scheduler 2>/dev/null)
    echo "$disk: $scheduler"
done

# 4. 检查挂载选项
echo "4. 挂载选项检查:"
mount | grep -E "ext4|xfs|btrfs" | while read line; do
    if echo "$line" | grep -q "noatime"; then
        echo "✓ $line"
    else
        echo "⚠ $line (建议添加noatime)"
    fi
done

# 5. 检查文件句柄限制
echo "5. 文件句柄限制:"
echo "系统最大: $(cat /proc/sys/fs/file-max)"
echo "当前使用: $(cat /proc/sys/fs/file-nr | cut -f1)"

echo "检查完成!"
EOF

chmod +x io_checklist.sh
```

### 自动化优化脚本
```bash
cat > auto_io_optimize.sh << 'EOF'
#!/bin/bash

echo "=== 自动I/O优化 ==="

# 优化所有块设备
for disk in $(lsblk -nd -o NAME); do
    echo "优化设备: $disk"
    
    # 检查设备类型
    if [ -f /sys/block/$disk/queue/rotational ]; then
        rotational=$(cat /sys/block/$disk/queue/rotational)
        
        if [ "$rotational" = "0" ]; then
            # SSD优化
            echo none > /sys/block/$disk/queue/scheduler 2>/dev/null
            echo 256 > /sys/block/$disk/queue/read_ahead_kb 2>/dev/null
            echo 0 > /sys/block/$disk/queue/add_random 2>/dev/null
            echo "SSD优化完成: $disk"
        else
            # HDD优化
            echo mq-deadline > /sys/block/$disk/queue/scheduler 2>/dev/null
            echo 4096 > /sys/block/$disk/queue/read_ahead_kb 2>/dev/null
            echo "HDD优化完成: $disk"
        fi
    fi
done

# 优化文件系统参数
echo 1000000 > /proc/sys/fs/file-max
echo 1048576 > /proc/sys/fs/aio-max-nr

echo "自动优化完成!"
EOF

chmod +x auto_io_optimize.sh
```

## 总结

I/O子系统就像城市的交通网络：
- **规划合理**：选对调度器和文件系统
- **监控到位**：盯紧I/O瓶颈和异常
- **优化有道**：SSD和HDD要区别对待
- **未雨绸缪**：容量规划和性能基准

核心原则记住这几条：
1. **知己知彼**：了解你的存储设备特性
2. **对症下药**：SSD、HDD、NVMe各有调优重点
3. **持续监控**：I/O问题往往是渐进的
4. **测试验证**：每次优化都要测量效果

I/O优化是个细致活儿，急不得，但一旦优化好了，整个系统都会感谢你！

下次咱们聊NUMA架构，那可是多核时代的必修课！
