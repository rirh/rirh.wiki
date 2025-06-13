# 传统存储SAN与NAS架构实战

## 开篇点题

这传统存储啊，就像老北京的四合院，看着古朴，用着踏实。SAN和NAS虽然年头不短了，但在企业环境里，那是真正的顶梁柱。咱们今天就来说说这两位"老戏骨"怎么搭台唱戏。

## SAN存储架构深度解析

### 核心架构组件
```bash
# SAN网络拓扑规划脚本
#!/bin/bash

# SAN Zone配置生成器
generate_san_zones() {
    local fabric_name=$1
    local hosts_file=$2
    local storage_file=$3
    
    echo "# SAN Zone配置 - ${fabric_name}"
    echo "zoneset activate name Zone_Set_${fabric_name}"
    
    while IFS=',' read -r host_name host_wwn storage_wwn; do
        zone_name="Zone_${host_name}_to_Storage"
        echo "zone name ${zone_name}"
        echo "  member fcid ${host_wwn}"
        echo "  member fcid ${storage_wwn}"
        echo "zone --add ${zone_name}"
    done < <(paste -d',' ${hosts_file} ${storage_file})
    
    echo "zoneset name Zone_Set_${fabric_name}"
    echo "zoneset activate name Zone_Set_${fabric_name}"
}

# 多路径配置优化
configure_multipath() {
    cat > /etc/multipath.conf << 'EOF'
defaults {
    user_friendly_names yes
    path_grouping_policy multibus
    path_selector "round-robin 0"
    failback immediate
    no_path_retry 12
    rr_min_io_rq 1
}

blacklist {
    devnode "^(ram|raw|loop|fd|md|dm-|sr|scd|st)[0-9]*"
    devnode "^hd[a-z]"
    devnode "^sda$"
}

devices {
    device {
        vendor "EMC"
        product "SYMMETRIX"
        path_grouping_policy group_by_prio
        prio alua
        hardware_handler "1 alua"
        path_checker tur
        features "1 queue_if_no_path"
        no_path_retry 24
    }
    device {
        vendor "NETAPP"
        product "LUN"
        path_grouping_policy group_by_prio
        prio alua
        hardware_handler "1 alua"
        path_checker directio
        features "1 queue_if_no_path"
        no_path_retry 24
    }
}
EOF
    
    systemctl reload multipathd
    multipath -F && multipath -v2
}

# LUN对齐检查脚本
check_lun_alignment() {
    echo "=== LUN对齐检查 ==="
    for device in $(lsblk -d -o NAME | grep -E '^sd|^dm-'); do
        if [[ -b "/dev/${device}" ]]; then
            fdisk_output=$(fdisk -l /dev/${device} 2>/dev/null | grep "^/dev/${device}")
            if [[ -n "$fdisk_output" ]]; then
                start_sector=$(echo "$fdisk_output" | awk '{print $2}')
                if (( start_sector % 8 == 0 )); then
                    echo "✓ /dev/${device}: 已对齐 (起始扇区: ${start_sector})"
                else
                    echo "✗ /dev/${device}: 未对齐 (起始扇区: ${start_sector})"
                fi
            fi
        fi
    done
}
```

### 性能调优核心要点
```bash
# SAN性能监控脚本
monitor_san_performance() {
    echo "=== SAN存储性能监控 ==="
    
    # FC HBA卡状态检查
    echo "--- FC HBA卡状态 ---"
    for hba in $(ls /sys/class/fc_host/); do
        echo "HBA: $hba"
        echo "  状态: $(cat /sys/class/fc_host/$hba/port_state)"
        echo "  速率: $(cat /sys/class/fc_host/$hba/speed)"
        echo "  拓扑: $(cat /sys/class/fc_host/$hba/port_type)"
    done
    
    # 多路径状态监控
    echo -e "\n--- 多路径状态 ---"
    multipath -ll | grep -E "(mpath|dm-|active|failed)"
    
    # I/O性能分析
    echo -e "\n--- 存储I/O性能 ---"
    iostat -x 1 3 | grep -E "(Device|sd|dm-)" | grep -v "Device"
    
    # 队列深度优化
    echo -e "\n--- 调整队列深度 ---"
    for device in $(lsscsi | grep -E "(EMC|NETAPP)" | awk '{print $7}' | sed 's|/dev/||'); do
        if [[ -f "/sys/block/${device}/queue/nr_requests" ]]; then
            echo 128 > /sys/block/${device}/queue/nr_requests
            echo "设置 ${device} 队列深度为 128"
        fi
    done
}

# SAN存储容量分析
analyze_san_capacity() {
    echo "=== SAN存储容量分析 ==="
    
    # LUN使用率统计
    echo "--- LUN使用率 ---"
    df -h | grep -E "^/dev/(sd|mapper)" | while read line; do
        device=$(echo $line | awk '{print $1}')
        used=$(echo $line | awk '{print $5}' | tr -d '%')
        if (( used > 80 )); then
            echo "⚠️  $line"
        else
            echo "✓  $line"
        fi
    done
    
    # 未使用LUN发现
    echo -e "\n--- 未使用LUN ---"
    lsblk -o NAME,SIZE,MOUNTPOINT | grep -E "sd|dm-" | grep -v "SWAP" | while read name size mount; do
        if [[ -z "$mount" && "$name" =~ ^sd ]]; then
            echo "未挂载: /dev/$name ($size)"
        fi
    done
}
```

## NAS存储架构与实现

### NFS高可用集群
```bash
# NFS高可用集群部署脚本
#!/bin/bash

setup_nfs_ha_cluster() {
    local vip=$1
    local nfs_export_path=$2
    
    # 安装必要组件
    yum install -y nfs-utils pacemaker corosync pcs fence-agents-all
    
    # 配置共享存储
    cat > /etc/exports << EOF
${nfs_export_path} *(rw,sync,no_root_squash,no_subtree_check)
EOF
    
    # Pacemaker集群配置
    pcs cluster setup nfs-cluster node1 node2 --start --enable
    pcs cluster auth node1 node2
    
    # 配置VIP资源
    pcs resource create VIP IPaddr2 ip=${vip} cidr_netmask=24 op monitor interval=30s
    
    # 配置NFS资源
    pcs resource create NFS_Server nfsserver nfs_shared_infodir=/var/lib/nfs/v4recovery \
        nfs_no_notify=true op monitor interval=30s
    
    # 配置导出目录资源
    pcs resource create NFS_Export exportfs \
        clientspec="*" \
        options="rw,sync,no_root_squash" \
        directory="${nfs_export_path}" \
        fsid=1 op monitor interval=30s
    
    # 资源组约束
    pcs constraint colocation add NFS_Export with VIP INFINITY
    pcs constraint order VIP then NFS_Server then NFS_Export
    
    echo "NFS HA集群配置完成，VIP: ${vip}"
}

# NFS性能调优
tune_nfs_performance() {
    # 服务端调优
    cat >> /etc/nfs.conf << 'EOF'
[nfsd]
threads=16
grace-time=90
lease-time=90

[exportfs]
cache-time=30

[mountd]
threads=8
EOF
    
    # 网络参数优化
    cat >> /etc/sysctl.conf << 'EOF'
# NFS网络优化
net.core.rmem_default = 262144
net.core.rmem_max = 16777216
net.core.wmem_default = 262144
net.core.wmem_max = 16777216
net.ipv4.tcp_rmem = 4096 87380 16777216
net.ipv4.tcp_wmem = 4096 65536 16777216
net.core.netdev_max_backlog = 5000
EOF
    
    sysctl -p
    systemctl restart nfs-server
}

# NFS客户端智能挂载
smart_nfs_mount() {
    local nfs_servers=("nfs1.example.com" "nfs2.example.com")
    local export_path="/data/shared"
    local mount_point="/mnt/shared"
    
    # 测试NFS服务器可用性
    for server in "${nfs_servers[@]}"; do
        if timeout 5 showmount -e "$server" >/dev/null 2>&1; then
            echo "发现可用NFS服务器: $server"
            
            # 高性能挂载选项
            mount_opts="rsize=1048576,wsize=1048576,hard,intr,timeo=600,retrans=2"
            
            if mount -t nfs -o "$mount_opts" "$server:$export_path" "$mount_point"; then
                echo "成功挂载: $server:$export_path -> $mount_point"
                
                # 添加到fstab（使用UUID标识）
                echo "$server:$export_path $mount_point nfs $mount_opts 0 0" >> /etc/fstab
                break
            fi
        fi
    done
}
```

### SMB/CIFS企业级部署
```bash
# Samba高级配置
configure_enterprise_samba() {
    # 主配置文件
    cat > /etc/samba/smb.conf << 'EOF'
[global]
    workgroup = WORKGROUP
    server string = Enterprise File Server
    netbios name = FILESERVER
    security = user
    map to guest = bad user
    
    # 性能优化
    socket options = TCP_NODELAY IPTOS_LOWDELAY SO_RCVBUF=524288 SO_SNDBUF=524288
    max xmit = 65535
    read raw = yes
    write raw = yes
    
    # 日志配置
    log file = /var/log/samba/%m.log
    max log size = 50000
    log level = 1
    
    # VFS模块
    vfs objects = acl_xattr fruit streams_xattr
    
    # 加密传输
    server min protocol = SMB2_10
    server max protocol = SMB3_11
    encrypt passwords = yes
    
[data]
    comment = 企业数据共享
    path = /data/shared
    valid users = @datagroup
    read only = no
    create mask = 0664
    directory mask = 0775
    force group = datagroup
    
    # 文件锁定
    strict locking = yes
    oplocks = yes
    level2 oplocks = yes
    
    # 回收站功能
    vfs objects = recycle
    recycle:repository = .recycle/%U
    recycle:keeptree = yes
    recycle:versions = yes
    
[homes]
    comment = 用户主目录
    valid users = %S
    read only = no
    browseable = no
    create mask = 0600
    directory mask = 0700
EOF

    # 设置SELinux上下文
    setsebool -P samba_enable_home_dirs on
    setsebool -P samba_export_all_rw on
    
    # 启动服务
    systemctl enable --now smb nmb
    
    echo "Samba企业级配置完成"
}

# 动态配额管理
manage_disk_quotas() {
    local filesystem=$1
    local user=$2
    local soft_limit=$3  # GB
    local hard_limit=$4  # GB
    
    # 启用配额
    mount -o remount,usrquota,grpquota "$filesystem"
    quotacheck -cum "$filesystem"
    quotaon "$filesystem"
    
    # 设置用户配额
    setquota -u "$user" $((soft_limit*1024*1024)) $((hard_limit*1024*1024)) 0 0 "$filesystem"
    
    echo "用户 $user 配额设置完成: 软限制 ${soft_limit}GB, 硬限制 ${hard_limit}GB"
}
```

## 存储虚拟化与自动化

### LVM高级管理
```bash
# LVM动态扩容自动化
automate_lvm_resize() {
    local vg_name=$1
    local lv_name=$2
    local target_size=$3  # 如 +10G 或 50%FREE
    
    echo "=== LVM自动扩容: $vg_name/$lv_name ==="
    
    # 检查VG剩余空间
    vg_free=$(vgs --noheadings -o vg_free --units g "$vg_name" | tr -d ' G')
    echo "VG剩余空间: ${vg_free}G"
    
    # 扩展LV
    if lvextend -L "$target_size" "/dev/$vg_name/$lv_name"; then
        echo "LV扩展成功"
        
        # 自动识别文件系统类型并扩展
        fs_type=$(blkid -o value -s TYPE "/dev/$vg_name/$lv_name")
        case "$fs_type" in
            "ext4"|"ext3")
                resize2fs "/dev/$vg_name/$lv_name"
                ;;
            "xfs")
                xfs_growfs "/dev/$vg_name/$lv_name"
                ;;
            *)
                echo "不支持的文件系统类型: $fs_type"
                return 1
                ;;
        esac
        
        echo "文件系统扩展完成"
    else
        echo "LV扩展失败"
        return 1
    fi
}

# LVM快照自动管理
manage_lvm_snapshots() {
    local vg_name=$1
    local lv_name=$2
    local snapshot_prefix=$3
    local retention_days=${4:-7}
    
    # 创建快照
    timestamp=$(date +%Y%m%d_%H%M%S)
    snapshot_name="${snapshot_prefix}_${timestamp}"
    
    lvcreate -L1G -s -n "$snapshot_name" "/dev/$vg_name/$lv_name"
    echo "创建快照: $snapshot_name"
    
    # 清理过期快照
    echo "清理 $retention_days 天前的快照..."
    cutoff_date=$(date -d "$retention_days days ago" +%Y%m%d)
    
    for snap in $(lvs --noheadings -o lv_name "$vg_name" | grep "$snapshot_prefix"); do
        snap_date=$(echo "$snap" | grep -o '[0-9]\{8\}')
        if [[ "$snap_date" -lt "$cutoff_date" ]]; then
            echo "删除过期快照: $snap"
            lvremove -f "/dev/$vg_name/$snap"
        fi
    done
}
```

### 存储性能基准测试
```bash
# 综合存储性能测试套件
comprehensive_storage_test() {
    local test_path=$1
    local test_size=${2:-1G}
    
    echo "=== 综合存储性能测试 ===="
    echo "测试路径: $test_path"
    echo "测试大小: $test_size"
    
    # 创建测试目录
    mkdir -p "$test_path/storage_test"
    cd "$test_path/storage_test"
    
    # 顺序写性能
    echo "--- 顺序写测试 ---"
    dd if=/dev/zero of=test_seq_write bs=1M count=1024 oflag=direct 2>&1 | \
        grep -E "(copied|MB/s)"
    
    # 顺序读性能
    echo "--- 顺序读测试 ---"
    echo 3 > /proc/sys/vm/drop_caches
    dd if=test_seq_write of=/dev/null bs=1M iflag=direct 2>&1 | \
        grep -E "(copied|MB/s)"
    
    # 随机I/O性能（使用fio）
    if command -v fio >/dev/null; then
        echo "--- 随机I/O测试 ---"
        fio --name=random_test \
            --ioengine=libaio \
            --rw=randrw \
            --rwmixread=70 \
            --bs=4k \
            --direct=1 \
            --numjobs=4 \
            --runtime=60 \
            --group_reporting \
            --filename=fio_test
    fi
    
    # IOPS测试
    echo "--- IOPS测试 ---"
    fio --name=iops_test \
        --ioengine=libaio \
        --rw=randread \
        --bs=4k \
        --direct=1 \
        --numjobs=8 \
        --runtime=30 \
        --group_reporting \
        --filename=iops_test | grep -E "(read:|IOPS=)"
    
    # 延迟测试
    echo "--- 延迟测试 ---"
    fio --name=latency_test \
        --ioengine=libaio \
        --rw=randread \
        --bs=4k \
        --direct=1 \
        --numjobs=1 \
        --runtime=30 \
        --filename=latency_test | grep -E "(clat|lat)"
    
    # 清理测试文件
    rm -f test_seq_write fio_test iops_test latency_test
    cd - >/dev/null
    rmdir "$test_path/storage_test"
    
    echo "存储性能测试完成"
}
```

## 实战经验总结

### 故障排查思路
- **SAN故障**: Zone配置 → HBA状态 → 交换机端口 → 存储阵列
- **NFS问题**: 网络连通性 → rpcbind服务 → 导出权限 → 客户端挂载选项
- **性能瓶颈**: I/O队列深度 → 多路径负载均衡 → 网络带宽 → 存储阵列cache

### 最佳实践要点
1. **多路径配置**: 至少双路径，推荐四路径冗余
2. **I/O队列深度**: 根据存储类型调整（SSD: 32-128, HDD: 8-16）
3. **文件系统选择**: XFS适合大文件，ext4适合小文件密集场景
4. **性能监控**: 建立基线数据，设置阈值告警

这传统存储虽然"年纪大了"，但底子厚实，用好了照样是企业数据的"定海神针"。关键是要理解其精髓，用心调教，它就能为你撑起半边天。
