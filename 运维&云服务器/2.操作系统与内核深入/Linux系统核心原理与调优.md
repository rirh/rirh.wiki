# Linux系统核心原理与调优

系统调优这活儿，不懂原理就是瞎摸象。Linux这个老伙计，表面温和，内心狂野，不把它的脾气摸透，早晚被坑。

## Linux系统架构概览

### 系统层次结构
```
用户空间 (User Space)
├── 应用程序 (Applications)
├── 系统库 (System Libraries) - glibc, musl
└── 系统调用接口 (System Call Interface)
─────────────────────────────────────────
内核空间 (Kernel Space)
├── 虚拟文件系统 (VFS)
├── 进程管理 (Process Management)
├── 内存管理 (Memory Management)
├── 网络协议栈 (Network Stack)
├── 设备驱动 (Device Drivers)
└── 硬件抽象层 (Hardware Abstraction)
─────────────────────────────────────────
硬件层 (Hardware)
└── CPU, Memory, Storage, Network
```

### 关键系统组件

**内核核心子系统**
```bash
# 查看内核版本和编译信息
uname -a
cat /proc/version

# 查看内核模块
lsmod | head -20
modinfo ext4

# 查看系统调用
strace -c ls /tmp 2>&1 | head -20
```

**系统启动流程**
```
BIOS/UEFI → Bootloader(GRUB) → Kernel → Init System(systemd) → Services
```

## 进程管理与调度深度解析

### 进程生命周期

**进程状态转换**
```python
"""
进程状态说明:
R (TASK_RUNNING): 正在运行或等待CPU
S (TASK_INTERRUPTIBLE): 可中断睡眠，等待事件
D (TASK_UNINTERRUPTIBLE): 不可中断睡眠，通常等待IO
T (TASK_STOPPED): 进程被停止(SIGSTOP)
Z (TASK_ZOMBIE): 僵尸进程，等待父进程回收
"""

import os
import subprocess
import time

class ProcessMonitor:
    def __init__(self):
        self.processes = {}
        
    def get_process_info(self, pid):
        """获取进程详细信息"""
        try:
            with open(f'/proc/{pid}/stat', 'r') as f:
                stat_data = f.read().strip().split()
                
            with open(f'/proc/{pid}/status', 'r') as f:
                status_data = f.read()
                
            return {
                'pid': int(stat_data[0]),
                'comm': stat_data[1].strip('()'),
                'state': stat_data[2],
                'ppid': int(stat_data[3]),
                'pgrp': int(stat_data[4]),
                'session': int(stat_data[5]),
                'utime': int(stat_data[13]),  # 用户态时间
                'stime': int(stat_data[14]),  # 内核态时间
                'priority': int(stat_data[17]),
                'nice': int(stat_data[18]),
                'threads': int(stat_data[19]),
                'vsize': int(stat_data[22]),  # 虚拟内存大小
                'rss': int(stat_data[23]),    # 物理内存页数
                'status_details': self._parse_status(status_data)
            }
        except Exception as e:
            return None
            
    def _parse_status(self, status_data):
        """解析/proc/pid/status文件"""
        status_dict = {}
        for line in status_data.split('\n'):
            if ':' in line:
                key, value = line.split(':', 1)
                status_dict[key.strip()] = value.strip()
        return status_dict
        
    def monitor_process_tree(self, root_pid):
        """监控进程树"""
        def get_children(pid):
            children = []
            try:
                output = subprocess.check_output(['pgrep', '-P', str(pid)])
                children = [int(p) for p in output.decode().strip().split('\n') if p]
            except subprocess.CalledProcessError:
                pass
            return children
            
        def print_tree(pid, level=0):
            info = self.get_process_info(pid)
            if info:
                indent = "  " * level
                print(f"{indent}{pid}: {info['comm']} [{info['state']}] "
                      f"CPU:{info['utime']+info['stime']} RSS:{info['rss']*4}KB")
                
                for child_pid in get_children(pid):
                    print_tree(child_pid, level + 1)
                    
        print_tree(root_pid)

# 使用示例
monitor = ProcessMonitor()
print("系统进程树 (PID 1):")
monitor.monitor_process_tree(1)
```

### CPU调度器原理

**CFS调度器（完全公平调度器）**
```bash
# 查看调度器统计信息
cat /proc/sched_debug

# 查看进程调度信息
cat /proc/1/sched

# 修改进程优先级
nice -n 10 command  # 启动时设置nice值
renice -10 -p 1234  # 修改运行中进程的nice值

# 查看实时调度策略
chrt -p 1234

# 设置实时调度
chrt -f -p 50 1234  # FIFO调度，优先级50
chrt -r -p 50 1234  # RR调度，优先级50
```

**调度参数调优**
```python
import os
import subprocess

class SchedulerTuner:
    def __init__(self):
        self.sched_path = "/sys/kernel/debug/sched"
        
    def get_scheduler_stats(self):
        """获取调度器统计信息"""
        stats = {}
        try:
            # CFS统计
            with open('/proc/sched_debug', 'r') as f:
                content = f.read()
                
            # 提取关键指标
            lines = content.split('\n')
            for line in lines:
                if 'nr_running' in line:
                    stats['running_tasks'] = int(line.split(':')[1].strip())
                elif 'load_avg' in line:
                    stats['load_avg'] = float(line.split(':')[1].strip())
                elif 'nr_switches' in line:
                    stats['context_switches'] = int(line.split(':')[1].strip())
                    
        except Exception as e:
            print(f"Error reading scheduler stats: {e}")
            
        return stats
        
    def tune_scheduler_parameters(self):
        """调优调度器参数"""
        tuning_params = {
            # CFS调度周期(纳秒)
            '/proc/sys/kernel/sched_latency_ns': '6000000',
            
            # 最小调度粒度(纳秒)  
            '/proc/sys/kernel/sched_min_granularity_ns': '750000',
            
            # 唤醒粒度(纳秒)
            '/proc/sys/kernel/sched_wakeup_granularity_ns': '1000000',
            
            # CPU绑定任务的迁移成本
            '/proc/sys/kernel/sched_migration_cost_ns': '500000',
            
            # NUMA平衡
            '/proc/sys/kernel/numa_balancing': '1',
            
            # 自动进程组调度
            '/proc/sys/kernel/sched_autogroup_enabled': '1'
        }
        
        for param, value in tuning_params.items():
            try:
                with open(param, 'w') as f:
                    f.write(value)
                print(f"Set {param} = {value}")
            except Exception as e:
                print(f"Failed to set {param}: {e}")
                
    def monitor_context_switches(self, interval=1, duration=60):
        """监控上下文切换"""
        print("监控上下文切换...")
        start_time = time.time()
        
        while time.time() - start_time < duration:
            try:
                with open('/proc/stat', 'r') as f:
                    for line in f:
                        if line.startswith('ctxt'):
                            ctxt_switches = int(line.split()[1])
                            print(f"Total context switches: {ctxt_switches}")
                            break
                            
                time.sleep(interval)
            except KeyboardInterrupt:
                break

# CPU亲和性设置
def set_cpu_affinity():
    """设置CPU亲和性"""
    
    # 查看当前CPU亲和性
    pid = os.getpid()
    current_affinity = os.sched_getaffinity(pid)
    print(f"Current CPU affinity: {current_affinity}")
    
    # 设置CPU亲和性到特定核心
    os.sched_setaffinity(pid, {0, 1})  # 绑定到CPU 0和1
    print(f"New CPU affinity: {os.sched_getaffinity(pid)}")
    
    # 使用taskset命令
    # taskset -c 0-3 command  # 绑定到CPU 0-3
    # taskset -p 0x0F 1234    # 设置进程1234到CPU 0-3
```

### 进程间通信（IPC）

**IPC机制对比**
```python
import os
import mmap
import time
import threading
import multiprocessing
from multiprocessing import shared_memory
import socket

class IPCDemo:
    def __init__(self):
        self.shared_data = None
        
    def pipe_communication(self):
        """管道通信"""
        # 创建管道
        read_fd, write_fd = os.pipe()
        
        pid = os.fork()
        if pid == 0:  # 子进程
            os.close(read_fd)
            os.write(write_fd, b"Hello from child!")
            os.close(write_fd)
            os._exit(0)
        else:  # 父进程
            os.close(write_fd)
            data = os.read(read_fd, 1024)
            print(f"Received: {data.decode()}")
            os.close(read_fd)
            os.waitpid(pid, 0)
            
    def shared_memory_communication(self):
        """共享内存通信"""
        # 创建共享内存
        shm_size = 1024
        shm = shared_memory.SharedMemory(create=True, size=shm_size)
        
        try:
            # 写入数据
            data = b"Shared memory data"
            shm.buf[:len(data)] = data
            
            # 创建子进程读取数据
            def read_shared_memory(shm_name):
                existing_shm = shared_memory.SharedMemory(name=shm_name)
                data = bytes(existing_shm.buf[:18])
                print(f"Read from shared memory: {data.decode()}")
                existing_shm.close()
                
            process = multiprocessing.Process(
                target=read_shared_memory, 
                args=(shm.name,)
            )
            process.start()
            process.join()
            
        finally:
            shm.close()
            shm.unlink()
            
    def message_queue_communication(self):
        """消息队列通信"""
        import queue
        import threading
        
        msg_queue = queue.Queue()
        
        def producer():
            for i in range(5):
                msg_queue.put(f"Message {i}")
                time.sleep(0.1)
                
        def consumer():
            while True:
                try:
                    msg = msg_queue.get(timeout=1)
                    print(f"Consumed: {msg}")
                    msg_queue.task_done()
                except queue.Empty:
                    break
                    
        # 启动生产者和消费者
        prod_thread = threading.Thread(target=producer)
        cons_thread = threading.Thread(target=consumer)
        
        prod_thread.start()
        cons_thread.start()
        
        prod_thread.join()
        cons_thread.join()
        
    def unix_socket_communication(self):
        """Unix域套接字通信"""
        socket_path = '/tmp/test_socket'
        
        # 删除已存在的socket文件
        try:
            os.unlink(socket_path)
        except FileNotFoundError:
            pass
            
        # 服务器端
        def server():
            server_sock = socket.socket(socket.AF_UNIX, socket.SOCK_STREAM)
            server_sock.bind(socket_path)
            server_sock.listen(1)
            
            print("Server listening...")
            conn, addr = server_sock.accept()
            
            data = conn.recv(1024)
            print(f"Server received: {data.decode()}")
            
            conn.send(b"ACK from server")
            conn.close()
            server_sock.close()
            
        # 客户端
        def client():
            time.sleep(0.1)  # 等待服务器启动
            client_sock = socket.socket(socket.AF_UNIX, socket.SOCK_STREAM)
            client_sock.connect(socket_path)
            
            client_sock.send(b"Hello from client")
            response = client_sock.recv(1024)
            print(f"Client received: {response.decode()}")
            
            client_sock.close()
            
        # 启动服务器和客户端线程
        server_thread = threading.Thread(target=server)
        client_thread = threading.Thread(target=client)
        
        server_thread.start()
        client_thread.start()
        
        server_thread.join()
        client_thread.join()
        
        # 清理
        try:
            os.unlink(socket_path)
        except FileNotFoundError:
            pass

# 演示各种IPC机制
if __name__ == "__main__":
    demo = IPCDemo()
    
    print("1. 管道通信:")
    demo.pipe_communication()
    
    print("\n2. 共享内存通信:")
    demo.shared_memory_communication()
    
    print("\n3. 消息队列通信:")
    demo.message_queue_communication()
    
    print("\n4. Unix域套接字通信:")
    demo.unix_socket_communication()
```

## 内存管理深度剖析

### 虚拟内存系统

**内存布局分析**
```python
import os
import mmap
import subprocess

class MemoryAnalyzer:
    def __init__(self):
        self.page_size = os.sysconf(os.sysconf_names['SC_PAGE_SIZE'])
        
    def analyze_process_memory(self, pid):
        """分析进程内存使用"""
        try:
            # 读取内存映射信息
            with open(f'/proc/{pid}/maps', 'r') as f:
                maps_content = f.read()
                
            # 读取内存统计信息
            with open(f'/proc/{pid}/status', 'r') as f:
                status_content = f.read()
                
            # 读取内存详细统计
            with open(f'/proc/{pid}/smaps', 'r') as f:
                smaps_content = f.read()
                
            return self._parse_memory_info(maps_content, status_content, smaps_content)
            
        except Exception as e:
            print(f"Error analyzing memory for PID {pid}: {e}")
            return None
            
    def _parse_memory_info(self, maps_content, status_content, smaps_content):
        """解析内存信息"""
        memory_info = {
            'regions': [],
            'summary': {},
            'detailed_stats': {}
        }
        
        # 解析内存区域
        for line in maps_content.strip().split('\n'):
            if line:
                parts = line.split()
                if len(parts) >= 5:
                    addr_range = parts[0]
                    permissions = parts[1]
                    offset = parts[2]
                    device = parts[3]
                    inode = parts[4]
                    pathname = parts[5] if len(parts) > 5 else ''
                    
                    start_addr, end_addr = addr_range.split('-')
                    size = int(end_addr, 16) - int(start_addr, 16)
                    
                    memory_info['regions'].append({
                        'start': start_addr,
                        'end': end_addr,
                        'size': size,
                        'permissions': permissions,
                        'offset': offset,
                        'device': device,
                        'inode': inode,
                        'pathname': pathname
                    })
                    
        # 解析状态信息
        for line in status_content.split('\n'):
            if ':' in line:
                key, value = line.split(':', 1)
                key = key.strip()
                value = value.strip()
                
                if key in ['VmPeak', 'VmSize', 'VmLck', 'VmPin', 'VmHWM', 
                          'VmRSS', 'VmData', 'VmStk', 'VmExe', 'VmLib', 
                          'VmPTE', 'VmSwap']:
                    memory_info['summary'][key] = value
                    
        return memory_info
        
    def monitor_memory_pressure(self):
        """监控内存压力"""
        memory_stats = {}
        
        # 读取系统内存信息
        with open('/proc/meminfo', 'r') as f:
            meminfo = f.read()
            
        for line in meminfo.split('\n'):
            if ':' in line:
                key, value = line.split(':', 1)
                key = key.strip()
                value = value.strip().split()[0]  # 取数值部分
                try:
                    memory_stats[key] = int(value)
                except ValueError:
                    continue
                    
        # 计算内存使用率
        total_mem = memory_stats.get('MemTotal', 0)
        free_mem = memory_stats.get('MemFree', 0)
        available_mem = memory_stats.get('MemAvailable', 0)
        buffers = memory_stats.get('Buffers', 0)
        cached = memory_stats.get('Cached', 0)
        
        used_mem = total_mem - free_mem - buffers - cached
        usage_percent = (used_mem / total_mem) * 100 if total_mem > 0 else 0
        
        print(f"内存使用情况:")
        print(f"  总内存: {total_mem // 1024} MB")
        print(f"  已用内存: {used_mem // 1024} MB")
        print(f"  可用内存: {available_mem // 1024} MB")
        print(f"  使用率: {usage_percent:.1f}%")
        print(f"  缓存: {cached // 1024} MB")
        print(f"  缓冲区: {buffers // 1024} MB")
        
        # 检查内存压力
        if usage_percent > 90:
            print("⚠️  内存压力过高!")
        elif usage_percent > 80:
            print("⚠️  内存使用率较高")
        else:
            print("✅ 内存使用正常")
            
        return memory_stats
        
    def analyze_memory_fragmentation(self):
        """分析内存碎片"""
        try:
            with open('/proc/buddyinfo', 'r') as f:
                buddyinfo = f.read()
                
            print("内存伙伴系统信息 (页面碎片分析):")
            for line in buddyinfo.strip().split('\n'):
                parts = line.split()
                if len(parts) >= 4:
                    node = parts[1]
                    zone = parts[3]
                    orders = parts[4:]
                    
                    print(f"  节点 {node}, 区域 {zone}:")
                    for i, count in enumerate(orders):
                        size_kb = (2 ** i) * (self.page_size // 1024)
                        print(f"    {size_kb}KB 块: {count} 个")
                        
        except Exception as e:
            print(f"Error reading buddy info: {e}")

# 内存调优工具
class MemoryTuner:
    def __init__(self):
        self.vm_params = '/proc/sys/vm/'
        
    def tune_vm_parameters(self):
        """调优虚拟内存参数"""
        tuning_params = {
            # 脏页回写阈值
            'dirty_ratio': '20',                    # 脏页占总内存比例
            'dirty_background_ratio': '10',         # 后台回写阈值
            
            # 交换分区使用倾向
            'swappiness': '10',                     # 降低swap使用(默认60)
            
            # 内存过量分配
            'overcommit_memory': '0',               # 启发式过量分配
            'overcommit_ratio': '50',               # 过量分配比例
            
            # 内存压缩
            'page_cluster': '3',                    # 页面聚集大小
            
            # NUMA内存分配策略
            'zone_reclaim_mode': '0',               # 禁用区域回收
            
            # 透明大页
            'nr_hugepages': '1024',                 # 大页数量
        }
        
        for param, value in tuning_params.items():
            param_path = os.path.join(self.vm_params, param)
            try:
                with open(param_path, 'w') as f:
                    f.write(value)
                print(f"Set {param} = {value}")
            except Exception as e:
                print(f"Failed to set {param}: {e}")
                
    def enable_transparent_hugepages(self):
        """启用透明大页"""
        thp_settings = {
            '/sys/kernel/mm/transparent_hugepage/enabled': 'madvise',
            '/sys/kernel/mm/transparent_hugepage/defrag': 'madvise',
            '/sys/kernel/mm/transparent_hugepage/use_zero_page': '1'
        }
        
        for path, value in thp_settings.items():
            try:
                with open(path, 'w') as f:
                    f.write(value)
                print(f"Set THP {path.split('/')[-1]} = {value}")
            except Exception as e:
                print(f"Failed to set THP setting: {e}")

# 使用示例
if __name__ == "__main__":
    analyzer = MemoryAnalyzer()
    tuner = MemoryTuner()
    
    print("=== 内存使用分析 ===")
    analyzer.monitor_memory_pressure()
    
    print("\n=== 内存碎片分析 ===")
    analyzer.analyze_memory_fragmentation()
    
    print("\n=== 进程内存分析 (PID 1) ===")
    mem_info = analyzer.analyze_process_memory(1)
    if mem_info:
        print(f"内存区域数: {len(mem_info['regions'])}")
        for key, value in mem_info['summary'].items():
            print(f"  {key}: {value}")
```

### NUMA架构优化

**NUMA拓扑分析**
```bash
# 查看NUMA拓扑
numactl --hardware
lscpu | grep NUMA

# 查看NUMA统计信息
numastat
cat /proc/numastat

# 查看进程的NUMA使用情况
numastat -p 1234

# NUMA内存绑定
numactl --membind=0 command         # 内存绑定到节点0
numactl --cpunodebind=0 command     # CPU绑定到节点0
numactl --interleave=all command    # 内存交错分配
```

**NUMA调优脚本**
```python
import os
import subprocess
import re

class NUMAOptimizer:
    def __init__(self):
        self.numa_nodes = self._detect_numa_nodes()
        
    def _detect_numa_nodes(self):
        """检测NUMA节点"""
        try:
            output = subprocess.check_output(['numactl', '--hardware'])
            lines = output.decode().split('\n')
            
            numa_nodes = {}
            current_node = None
            
            for line in lines:
                if 'node' in line and 'cpus:' in line:
                    match = re.search(r'node (\d+) cpus: (.*)', line)
                    if match:
                        node_id = int(match.group(1))
                        cpus = [int(x) for x in match.group(2).split() if x.isdigit()]
                        numa_nodes[node_id] = {'cpus': cpus}
                        current_node = node_id
                        
                elif 'node' in line and 'size:' in line and current_node is not None:
                    match = re.search(r'node \d+ size: (\d+) MB', line)
                    if match:
                        numa_nodes[current_node]['memory_mb'] = int(match.group(1))
                        
        except Exception as e:
            print(f"Error detecting NUMA nodes: {e}")
            return {}
            
        return numa_nodes
        
    def analyze_numa_usage(self):
        """分析NUMA使用情况"""
        print("NUMA节点信息:")
        for node_id, info in self.numa_nodes.items():
            print(f"  节点 {node_id}:")
            print(f"    CPU: {info['cpus']}")
            print(f"    内存: {info.get('memory_mb', 'Unknown')} MB")
            
        # 获取NUMA统计信息
        try:
            with open('/proc/numastat', 'r') as f:
                numastat_content = f.read()
                
            print("\nNUMA统计信息:")
            lines = numastat_content.strip().split('\n')
            headers = lines[0].split()
            
            for line in lines[1:]:
                parts = line.split()
                if parts:
                    stat_name = parts[0]
                    values = parts[1:]
                    print(f"  {stat_name}:")
                    for i, value in enumerate(values):
                        if i < len(headers):
                            print(f"    {headers[i]}: {value}")
                            
        except Exception as e:
            print(f"Error reading NUMA stats: {e}")
            
    def optimize_process_numa_placement(self, pid, preferred_node=0):
        """优化进程NUMA放置"""
        try:
            # 获取进程当前NUMA使用情况
            numa_maps_path = f'/proc/{pid}/numa_maps'
            if os.path.exists(numa_maps_path):
                with open(numa_maps_path, 'r') as f:
                    numa_maps = f.read()
                    
                print(f"进程 {pid} 当前NUMA映射:")
                for line in numa_maps.split('\n')[:10]:  # 只显示前10行
                    if line:
                        print(f"  {line}")
                        
            # 设置CPU和内存亲和性到指定节点
            if preferred_node in self.numa_nodes:
                cpus = self.numa_nodes[preferred_node]['cpus']
                cpu_mask = 0
                for cpu in cpus:
                    cpu_mask |= (1 << cpu)
                    
                # 设置CPU亲和性
                os.sched_setaffinity(pid, set(cpus))
                print(f"设置进程 {pid} CPU亲和性到节点 {preferred_node} (CPUs: {cpus})")
                
                # 使用numactl设置内存策略
                subprocess.run([
                    'numactl', '--pid', str(pid), 
                    '--membind', str(preferred_node)
                ], check=False)
                print(f"设置进程 {pid} 内存绑定到节点 {preferred_node}")
                
        except Exception as e:
            print(f"Error optimizing NUMA placement: {e}")
            
    def monitor_numa_balancing(self):
        """监控NUMA平衡"""
        numa_balancing_stats = {}
        
        # 读取NUMA平衡统计
        stats_files = [
            '/proc/sys/kernel/numa_balancing',
            '/sys/kernel/debug/sched_features'
        ]
        
        for stats_file in stats_files:
            try:
                if os.path.exists(stats_file):
                    with open(stats_file, 'r') as f:
                        content = f.read().strip()
                        numa_balancing_stats[stats_file] = content
                        
            except Exception as e:
                print(f"Error reading {stats_file}: {e}")
                
        return numa_balancing_stats
        
    def tune_numa_parameters(self):
        """调优NUMA参数"""
        numa_params = {
            # 启用NUMA平衡
            '/proc/sys/kernel/numa_balancing': '1',
            
            # NUMA平衡扫描延迟
            '/proc/sys/kernel/numa_balancing_scan_delay_ms': '1000',
            
            # NUMA平衡扫描周期
            '/proc/sys/kernel/numa_balancing_scan_period_min_ms': '1000',
            '/proc/sys/kernel/numa_balancing_scan_period_max_ms': '60000',
            
            # NUMA平衡扫描大小
            '/proc/sys/kernel/numa_balancing_scan_size_mb': '256',
            
            # 禁用区域回收
            '/proc/sys/vm/zone_reclaim_mode': '0'
        }
        
        for param, value in numa_params.items():
            try:
                if os.path.exists(param):
                    with open(param, 'w') as f:
                        f.write(value)
                    print(f"Set {param} = {value}")
            except Exception as e:
                print(f"Failed to set {param}: {e}")

# 使用示例
if __name__ == "__main__":
    optimizer = NUMAOptimizer()
    
    print("=== NUMA拓扑分析 ===")
    optimizer.analyze_numa_usage()
    
    print("\n=== NUMA参数调优 ===")
    optimizer.tune_numa_parameters()
    
    print("\n=== NUMA平衡监控 ===")
    balancing_stats = optimizer.monitor_numa_balancing()
    for file_path, content in balancing_stats.items():
        print(f"{file_path}: {content}")
```

## I/O子系统深度优化

### 存储I/O栈分析

**I/O调度器对比**
```bash
# 查看当前I/O调度器
cat /sys/block/sda/queue/scheduler

# 可用的I/O调度器
# [mq-deadline] kyber bfq none

# 临时修改I/O调度器
echo mq-deadline > /sys/block/sda/queue/scheduler

# 永久修改(添加到内核参数)
# elevator=mq-deadline
```

**I/O性能监控**
```python
import time
import subprocess
import json
import os

class IOPerformanceMonitor:
    def __init__(self):
        self.devices = self._get_block_devices()
        
    def _get_block_devices(self):
        """获取块设备列表"""
        devices = []
        try:
            with open('/proc/diskstats', 'r') as f:
                for line in f:
                    parts = line.split()
                    if len(parts) >= 3:
                        device = parts[2]
                        # 过滤掉分区和循环设备
                        if not any(device.endswith(str(i)) for i in range(10)) and \
                           not device.startswith('loop'):
                            devices.append(device)
        except Exception as e:
            print(f"Error getting block devices: {e}")
            
        return devices
        
    def get_io_stats(self, device):
        """获取设备I/O统计信息"""
        stats = {}
        try:
            with open('/proc/diskstats', 'r') as f:
                for line in f:
                    parts = line.split()
                    if len(parts) >= 14 and parts[2] == device:
                        stats = {
                            'reads_completed': int(parts[3]),
                            'reads_merged': int(parts[4]),
                            'sectors_read': int(parts[5]),
                            'read_time_ms': int(parts[6]),
                            'writes_completed': int(parts[7]),
                            'writes_merged': int(parts[8]),
                            'sectors_written': int(parts[9]),
                            'write_time_ms': int(parts[10]),
                            'ios_in_progress': int(parts[11]),
                            'io_time_ms': int(parts[12]),
                            'weighted_io_time_ms': int(parts[13])
                        }
                        break
                        
        except Exception as e:
            print(f"Error reading disk stats for {device}: {e}")
            
        return stats
        
    def calculate_io_metrics(self, device, interval=1):
        """计算I/O性能指标"""
        # 第一次采样
        stats1 = self.get_io_stats(device)
        if not stats1:
            return None
            
        time.sleep(interval)
        
        # 第二次采样
        stats2 = self.get_io_stats(device)
        if not stats2:
            return None
            
        # 计算差值
        delta_stats = {}
        for key in stats1:
            delta_stats[key] = stats2[key] - stats1[key]
            
        # 计算性能指标
        metrics = {
            'device': device,
            'read_iops': delta_stats['reads_completed'] / interval,
            'write_iops': delta_stats['writes_completed'] / interval,
            'total_iops': (delta_stats['reads_completed'] + delta_stats['writes_completed']) / interval,
            'read_throughput_mb': (delta_stats['sectors_read'] * 512) / (1024 * 1024 * interval),
            'write_throughput_mb': (delta_stats['sectors_written'] * 512) / (1024 * 1024 * interval),
            'util_percent': (delta_stats['io_time_ms'] / (interval * 1000)) * 100,
            'avg_read_latency_ms': delta_stats['read_time_ms'] / max(delta_stats['reads_completed'], 1),
            'avg_write_latency_ms': delta_stats['write_time_ms'] / max(delta_stats['writes_completed'], 1),
        }
        
        return metrics
        
    def monitor_io_performance(self, duration=60, interval=5):
        """监控I/O性能"""
        print(f"监控I/O性能 {duration}秒 (采样间隔: {interval}秒)")
        print("-" * 100)
        print(f"{'设备':<8} {'读IOPS':<8} {'写IOPS':<8} {'读MB/s':<8} {'写MB/s':<8} {'利用率%':<8} {'读延迟ms':<10} {'写延迟ms':<10}")
        print("-" * 100)
        
        start_time = time.time()
        while time.time() - start_time < duration:
            for device in self.devices:
                metrics = self.calculate_io_metrics(device, interval)
                if metrics:
                    print(f"{metrics['device']:<8} "
                          f"{metrics['read_iops']:<8.1f} "
                          f"{metrics['write_iops']:<8.1f} "
                          f"{metrics['read_throughput_mb']:<8.1f} "
                          f"{metrics['write_throughput_mb']:<8.1f} "
                          f"{metrics['util_percent']:<8.1f} "
                          f"{metrics['avg_read_latency_ms']:<10.1f} "
                          f"{metrics['avg_write_latency_ms']:<10.1f}")
                          
            print("-" * 100)
            
    def analyze_io_queue_depth(self, device):
        """分析I/O队列深度"""
        queue_stats = {}
        
        # 读取队列信息
        queue_path = f'/sys/block/{device}/queue'
        if os.path.exists(queue_path):
            queue_files = {
                'nr_requests': 'nr_requests',
                'max_sectors_kb': 'max_sectors_kb',
                'read_ahead_kb': 'read_ahead_kb',
                'scheduler': 'scheduler',
                'rq_affinity': 'rq_affinity'
            }
            
            for key, filename in queue_files.items():
                file_path = os.path.join(queue_path, filename)
                try:
                    if os.path.exists(file_path):
                        with open(file_path, 'r') as f:
                            content = f.read().strip()
                            queue_stats[key] = content
                except Exception as e:
                    print(f"Error reading {file_path}: {e}")
                    
        return queue_stats

class IOOptimizer:
    def __init__(self):
        self.block_devices = self._get_block_devices()
        
    def _get_block_devices(self):
        """获取块设备列表"""
        devices = []
        for device_dir in os.listdir('/sys/block'):
            if not device_dir.startswith('loop') and not device_dir.startswith('ram'):
                devices.append(device_dir)
        return devices
        
    def optimize_io_scheduler(self, device, workload_type='mixed'):
        """优化I/O调度器"""
        scheduler_recommendations = {
            'database': 'mq-deadline',      # 数据库工作负载
            'mixed': 'mq-deadline',         # 混合工作负载
            'throughput': 'kyber',          # 高吞吐量工作负载
            'latency': 'bfq',               # 低延迟工作负载
            'ssd': 'none'                   # SSD无需调度器
        }
        
        recommended_scheduler = scheduler_recommendations.get(workload_type, 'mq-deadline')
        scheduler_path = f'/sys/block/{device}/queue/scheduler'
        
        try:
            # 检查可用调度器
            with open(scheduler_path, 'r') as f:
                available_schedulers = f.read().strip()
                
            if recommended_scheduler in available_schedulers:
                with open(scheduler_path, 'w') as f:
                    f.write(recommended_scheduler)
                print(f"设置 {device} I/O调度器为 {recommended_scheduler}")
            else:
                print(f"调度器 {recommended_scheduler} 不可用于 {device}")
                
        except Exception as e:
            print(f"设置I/O调度器失败: {e}")
            
    def tune_io_parameters(self, device, workload_type='mixed'):
        """调优I/O参数"""
        base_path = f'/sys/block/{device}/queue'
        
        # 不同工作负载的参数配置
        io_configs = {
            'database': {
                'nr_requests': '256',           # 增加请求队列深度
                'read_ahead_kb': '4096',        # 适中的预读
                'max_sectors_kb': '1024',       # 大扇区大小
                'rq_affinity': '2'              # CPU亲和性
            },
            'mixed': {
                'nr_requests': '128',
                'read_ahead_kb': '2048',
                'max_sectors_kb': '512',
                'rq_affinity': '1'
            },
            'throughput': {
                'nr_requests': '512',           # 大队列深度
                'read_ahead_kb': '8192',        # 大预读
                'max_sectors_kb': '2048',       # 大扇区
                'rq_affinity': '2'
            },
            'latency': {
                'nr_requests': '64',            # 小队列深度
                'read_ahead_kb': '1024',        # 小预读
                'max_sectors_kb': '256',        # 小扇区
                'rq_affinity': '2'
            }
        }
        
        config = io_configs.get(workload_type, io_configs['mixed'])
        
        for param, value in config.items():
            param_path = os.path.join(base_path, param)
            try:
                if os.path.exists(param_path):
                    with open(param_path, 'w') as f:
                        f.write(value)
                    print(f"设置 {device} {param} = {value}")
            except Exception as e:
                print(f"设置参数失败 {param}: {e}")
                
    def configure_ssd_optimization(self, device):
        """SSD优化配置"""
        ssd_params = {
            'scheduler': 'none',                # 禁用I/O调度器
            'nr_requests': '64',                # 小队列深度
            'read_ahead_kb': '0',               # 禁用预读
            'rotational': '0',                  # 标记为非旋转设备
            'add_random': '0',                  # 不添加随机性
            'rq_affinity': '2'                  # CPU亲和性
        }
        
        base_path = f'/sys/block/{device}/queue'
        
        for param, value in ssd_params.items():
            param_path = os.path.join(base_path, param)
            try:
                if os.path.exists(param_path):
                    with open(param_path, 'w') as f:
                        f.write(value)
                    print(f"SSD优化: 设置 {device} {param} = {value}")
            except Exception as e:
                print(f"SSD优化失败 {param}: {e}")
                
        # 启用TRIM支持
        try:
            subprocess.run(['fstrim', '-v', '/'], check=False)
            print("执行TRIM操作")
        except Exception as e:
            print(f"TRIM操作失败: {e}")

# 文件系统优化
class FilesystemOptimizer:
    def __init__(self):
        self.mount_points = self._get_mount_points()
        
    def _get_mount_points(self):
        """获取挂载点信息"""
        mount_points = []
        try:
            with open('/proc/mounts', 'r') as f:
                for line in f:
                    parts = line.split()
                    if len(parts) >= 6:
                        device = parts[0]
                        mount_point = parts[1]
                        fs_type = parts[2]
                        options = parts[3]
                        
                        # 过滤系统文件系统
                        if not any(mount_point.startswith(prefix) for prefix in 
                                 ['/proc', '/sys', '/dev', '/run']):
                            mount_points.append({
                                'device': device,
                                'mount_point': mount_point,
                                'fs_type': fs_type,
                                'options': options
                            })
        except Exception as e:
            print(f"Error reading mount points: {e}")
            
        return mount_points
        
    def optimize_ext4_parameters(self, mount_point):
        """优化ext4文件系统参数"""
        ext4_optimizations = [
            'noatime',          # 禁用访问时间更新
            'nodiratime',       # 禁用目录访问时间更新
            'data=writeback',   # 回写模式(性能优先)
            'barrier=0',        # 禁用写屏障(需要UPS保护)
            'nobh',             # 禁用缓冲区头
            'commit=60'         # 延长提交间隔
        ]
        
        print(f"ext4优化建议 ({mount_point}):")
        print("  挂载选项:", ','.join(ext4_optimizations))
        
        # 检查当前挂载选项
        for mp_info in self.mount_points:
            if mp_info['mount_point'] == mount_point:
                current_options = mp_info['options'].split(',')
                print(f"  当前选项: {mp_info['options']}")
                
                missing_options = []
                for opt in ext4_optimizations:
                    if opt not in current_options:
                        missing_options.append(opt)
                        
                if missing_options:
                    print(f"  建议添加: {','.join(missing_options)}")
                else:
                    print("  ✅ 已优化")
                break
                
    def analyze_filesystem_performance(self, path='/'):
        """分析文件系统性能"""
        print(f"分析文件系统性能: {path}")
        
        # 使用iostat分析I/O性能
        try:
            result = subprocess.run(['iostat', '-x', '1', '2'], 
                                  capture_output=True, text=True)
            if result.returncode == 0:
                print("I/O统计信息:")
                print(result.stdout)
        except Exception as e:
            print(f"执行iostat失败: {e}")
            
        # 使用iotop分析进程I/O
        try:
            result = subprocess.run(['iotop', '-a', '-o', '-d', '1', '-n', '1'], 
                                  capture_output=True, text=True)
            if result.returncode == 0:
                print("\n进程I/O统计:")
                print(result.stdout)
        except Exception as e:
            print(f"执行iotop失败: {e}")

# 使用示例
if __name__ == "__main__":
    io_monitor = IOPerformanceMonitor()
    io_optimizer = IOOptimizer()
    fs_optimizer = FilesystemOptimizer()
    
    print("=== I/O性能监控 ===")
    # io_monitor.monitor_io_performance(duration=30, interval=5)
    
    print("\n=== I/O参数优化 ===")
    devices = io_optimizer.block_devices
    for device in devices[:1]:  # 只优化第一个设备作为示例
        print(f"\n优化设备: {device}")
        io_optimizer.optimize_io_scheduler(device, 'mixed')
        io_optimizer.tune_io_parameters(device, 'mixed')
        
        # 如果是SSD，进行SSD优化
        # io_optimizer.configure_ssd_optimization(device)
        
    print("\n=== 文件系统优化 ===")
    fs_optimizer.optimize_ext4_parameters('/')
```

## 总结

Linux系统调优是个技术活，也是个耐心活：

**核心要点**：
1. **了解原理**：不懂原理的调优都是瞎搞
2. **监控先行**：先监控再调优，数据说话
3. **渐进调整**：一次改一个参数，观察效果
4. **测试验证**：调优后要测试，确保真的有效果

**调优顺序**：
1. **CPU调度**：先搞定进程调度和亲和性
2. **内存管理**：优化内存分配和NUMA
3. **I/O子系统**：调优存储和文件系统
4. **网络栈**：最后优化网络性能

**注意事项**：
- 不同工作负载需要不同的调优策略
- 调优参数要根据硬件配置调整
- 生产环境调优要谨慎，先在测试环境验证
- 做好配置备份，随时能回滚

记住：系统调优没有银弹，只有适合自己业务场景的最佳实践。别照搬网上的参数，要结合实际情况分析。
