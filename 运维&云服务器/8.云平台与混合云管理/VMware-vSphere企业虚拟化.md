# VMware vSphere企业虚拟化

> vSphere就是虚拟化界的"老炮儿"，企业级应用的金标准，贵是贵点，但那个稳定性没得说。

## 环境规划

### 硬件架构设计
```bash
# 生产环境推荐配置
ESXi主机配置：
- CPU: 双路至强, 24核心起步
- 内存: 256GB+ (支持ECC)
- 存储: 本地SSD + 共享存储(SAN/NAS)
- 网络: 双万兆网卡 + 管理网卡

vCenter服务器：
- CPU: 8vCPU
- 内存: 24GB
- 存储: 700GB
- 操作系统: Windows Server 2019/VMware Appliance

共享存储：
- iSCSI/FC SAN存储
- NFS存储
- vSAN超融合存储
```

### 网络架构规划
```bash
# VLAN规划示例
VLAN 100: 管理网络 (192.168.100.0/24)
VLAN 200: vMotion网络 (192.168.200.0/24)  
VLAN 300: 存储网络 (192.168.300.0/24)
VLAN 400: 虚拟机网络 (192.168.400.0/24)
VLAN 500: DMZ网络 (10.10.10.0/24)

# 网络冗余设计
物理交换机: 双活配置
ESXi网卡: 网卡绑定(Team)
虚拟交换机: 分布式交换机
```

## ESXi主机部署

### 系统安装配置
```bash
# ESXi安装后基本配置
# 1. 通过DCUI配置管理网络
Configure Management Network
  -> Network Adapters (选择管理网卡)
  -> IP Configuration (配置静态IP)
  -> DNS Configuration (配置DNS服务器)

# 2. 启用SSH服务
Troubleshooting Options
  -> Enable SSH
  -> Enable ESXi Shell

# 3. 通过SSH登录进行高级配置
vim-cmd hostsvc/enable_ssh
vim-cmd hostsvc/start_ssh

# 配置NTP服务
esxcli system ntp set --server="192.168.1.10,192.168.1.11"
esxcli system ntp set --enabled=true
esxcli system ntp start

# 配置主机名
esxcli system hostname set --fqdn="esxi01.company.com"
```

### 存储配置
```bash
# iSCSI存储配置
# 启用软件iSCSI适配器
esxcli iscsi software set --enabled=true

# 配置iSCSI适配器
vmkiscsi-tool -I -l vmhba33

# 添加iSCSI目标
esxcli iscsi adapter discovery sendtarget add --adapter=vmhba33 --address=192.168.300.100

# 重新扫描适配器
esxcli storage core adapter rescan --adapter=vmhba33

# 查看发现的LUN
esxcli storage core device list

# 创建VMFS数据存储
partedUtil getptbl /vmfs/devices/disks/naa.xxx
vmkfstools -C vmfs6 -S datastore01 /vmfs/devices/disks/naa.xxx
```

### 网络配置
```bash
# 创建标准交换机
esxcli network vswitch standard add --vswitch-name=vSwitch1

# 添加物理网卡到交换机
esxcli network vswitch standard uplink add --uplink-name=vmnic1 --vswitch-name=vSwitch1

# 创建端口组
esxcli network vswitch standard portgroup add --portgroup-name="VM Network" --vswitch-name=vSwitch1

# 配置VLAN
esxcli network vswitch standard portgroup set --portgroup-name="VM Network" --vlan-id=400

# 创建VMkernel接口
esxcli network ip interface add --interface-name=vmk1 --portgroup-name="vMotion"
esxcli network ip interface ipv4 set --interface-name=vmk1 --ipv4=192.168.200.10 --netmask=255.255.255.0 --type=static

# 启用vMotion
esxcli network ip interface tag add --interface-name=vmk1 --tagname=VMotion
```

## vCenter Server部署

### VCSA部署
```bash
# 使用VCSA ISO进行部署
# 阶段1: 部署设备
{
    "__version": "2.13.0",
    "__comments": "vCenter Server Appliance deployment configuration",
    "new_vcsa": {
        "esxi": {
            "hostname": "192.168.100.10",
            "username": "root",
            "password": "VMware123!",
            "deployment_network": "VM Network",
            "datastore": "datastore1"
        },
        "appliance": {
            "thin_disk_mode": true,
            "deployment_option": "small",
            "name": "vcenter01"
        },
        "network": {
            "ip_family": "ipv4",
            "mode": "static",
            "ip": "192.168.100.20",
            "dns_servers": ["192.168.1.10", "192.168.1.11"],
            "prefix": "24",
            "gateway": "192.168.100.1",
            "system_name": "vcenter01.company.com"
        },
        "os": {
            "password": "VMware123!",
            "ntp_servers": "192.168.1.10",
            "ssh_enable": true
        },
        "sso": {
            "password": "VMware123!",
            "domain_name": "vsphere.local"
        }
    },
    "ceip": {
        "settings": {
            "ceip_enabled": false
        }
    }
}

# 阶段2: 配置vCenter
vcsa-deploy install --accept-eula --acknowledge-ceip vcsa_deployment_config.json
```

### 数据中心和集群配置
```powershell
# PowerCLI脚本配置
Import-Module VMware.VimAutomation.Core

# 连接vCenter
Connect-VIServer -Server vcenter01.company.com -User administrator@vsphere.local -Password VMware123!

# 创建数据中心
New-Datacenter -Name "Production DC" -Location (Get-Folder -NoRecursion)

# 创建集群
$datacenter = Get-Datacenter "Production DC"
New-Cluster -Name "Production Cluster" -Location $datacenter -HAEnabled -DrsEnabled

# 添加主机到集群
$cluster = Get-Cluster "Production Cluster"
Add-VMHost -Name 192.168.100.10 -Location $cluster -User root -Password VMware123! -Force
Add-VMHost -Name 192.168.100.11 -Location $cluster -User root -Password VMware123! -Force
Add-VMHost -Name 192.168.100.12 -Location $cluster -User root -Password VMware123! -Force

# 配置HA
$spec = New-Object VMware.Vim.ClusterConfigSpecEx
$spec.DasConfig = New-Object VMware.Vim.ClusterDasConfigInfo
$spec.DasConfig.Enabled = $true
$spec.DasConfig.FailoverLevel = 1
$spec.DasConfig.AdmissionControlEnabled = $true

$cluster.ExtensionData.ReconfigureComputeResource($spec, $true)
```

## 分布式交换机配置

### vDS创建和配置
```powershell
# 创建分布式交换机
$datacenter = Get-Datacenter "Production DC"
$vds = New-VDSwitch -Name "Production-vDS" -Location $datacenter -NumUplinkPorts 4

# 添加主机到vDS
$vmhost1 = Get-VMHost 192.168.100.10
$vmhost2 = Get-VMHost 192.168.100.11
$vmhost3 = Get-VMHost 192.168.100.12

Add-VDSwitchVMHost -VDSwitch $vds -VMHost $vmhost1
Add-VDSwitchVMHost -VDSwitch $vds -VMHost $vmhost2  
Add-VDSwitchVMHost -VDSwitch $vds -VMHost $vmhost3

# 添加物理网卡
$pnic1 = Get-VMHostNetworkAdapter -VMHost $vmhost1 -Physical -Name vmnic0
$pnic2 = Get-VMHostNetworkAdapter -VMHost $vmhost1 -Physical -Name vmnic1
Add-VDSwitchPhysicalNetworkAdapter -DistributedSwitch $vds -VMHostPhysicalNic $pnic1,$pnic2 -Confirm:$false

# 创建端口组
New-VDPortgroup -VDSwitch $vds -Name "Production-VM" -VlanId 400
New-VDPortgroup -VDSwitch $vds -Name "DMZ-VM" -VlanId 500
New-VDPortgroup -VDSwitch $vds -Name "Management" -VlanId 100

# 迁移VMkernel接口
$vmk0 = Get-VMHostNetworkAdapter -VMHost $vmhost1 -Name vmk0
$mgmtpg = Get-VDPortgroup -VDSwitch $vds -Name "Management"
Set-VMHostNetworkAdapter -VirtualNic $vmk0 -PortGroup $mgmtpg -Confirm:$false
```

## 虚拟机管理

### 模板创建和部署
```powershell
# 创建Windows模板
$vmhost = Get-VMHost 192.168.100.10
$datastore = Get-Datastore "shared-storage-01"
$portgroup = Get-VDPortgroup "Production-VM"

# 创建虚拟机
$vm = New-VM -Name "Windows2019-Template" -VMHost $vmhost -Datastore $datastore -NumCpu 2 -MemoryGB 4 -DiskGB 60 -NetworkName $portgroup.Name -GuestId windows9Server64Guest

# 安装操作系统和必要软件后，创建模板
New-Template -VM $vm -Name "Windows2019-Template" -Location (Get-Folder "Templates")

# 批量部署虚拟机
$template = Get-Template "Windows2019-Template"
$customSpec = Get-OSCustomizationSpec "Windows-Spec"

1..10 | ForEach-Object {
    $vmName = "WebServer-{0:D2}" -f $_
    New-VM -Name $vmName -Template $template -OSCustomizationSpec $customSpec -VMHost (Get-VMHost | Get-Random) -Datastore (Get-Datastore | Get-Random)
}
```

### 自动化运维脚本
```powershell
# 虚拟机健康检查脚本
function Check-VMHealth {
    param(
        [string]$vCenterServer,
        [string]$Username,
        [string]$Password
    )
    
    Connect-VIServer -Server $vCenterServer -User $Username -Password $Password
    
    $report = @()
    
    # 检查虚拟机状态
    $vms = Get-VM
    foreach ($vm in $vms) {
        $vmInfo = [PSCustomObject]@{
            Name = $vm.Name
            PowerState = $vm.PowerState
            CPUUsage = [math]::Round($vm.ExtensionData.Summary.QuickStats.OverallCpuUsage / $vm.NumCpu, 2)
            MemoryUsage = [math]::Round(($vm.ExtensionData.Summary.QuickStats.GuestMemoryUsage / $vm.MemoryGB) * 100, 2)
            Tools = $vm.ExtensionData.Guest.ToolsStatus
            ToolsVersion = $vm.ExtensionData.Guest.ToolsVersion
        }
        $report += $vmInfo
    }
    
    # 检查快照
    $snapshots = Get-VM | Get-Snapshot
    if ($snapshots) {
        Write-Warning "发现以下虚拟机存在快照:"
        $snapshots | ForEach-Object {
            Write-Host "$($_.VM.Name): $($_.Name) - 创建时间: $($_.Created)"
        }
    }
    
    # 检查存储使用率
    $datastores = Get-Datastore
    foreach ($ds in $datastores) {
        $usage = [math]::Round((($ds.CapacityGB - $ds.FreeSpaceGB) / $ds.CapacityGB) * 100, 2)
        if ($usage -gt 80) {
            Write-Warning "数据存储 $($ds.Name) 使用率过高: $usage%"
        }
    }
    
    return $report
}

# 执行健康检查
$healthReport = Check-VMHealth -vCenterServer "vcenter01.company.com" -Username "administrator@vsphere.local" -Password "VMware123!"
$healthReport | Export-Csv -Path "VMHealthReport-$(Get-Date -Format 'yyyyMMdd').csv" -NoTypeInformation
```

## 高可用性配置

### vSphere HA配置
```powershell
# 高级HA配置
$cluster = Get-Cluster "Production Cluster"
$spec = New-Object VMware.Vim.ClusterConfigSpecEx

# HA基本配置
$spec.DasConfig = New-Object VMware.Vim.ClusterDasConfigInfo
$spec.DasConfig.Enabled = $true
$spec.DasConfig.HostMonitoring = "enabled"
$spec.DasConfig.FailoverLevel = 1
$spec.DasConfig.VmMonitoring = "vmMonitoringOnly"

# 准入控制策略
$spec.DasConfig.AdmissionControlEnabled = $true
$admissionControlPolicy = New-Object VMware.Vim.ClusterFailoverLevelAdmissionControlPolicy
$admissionControlPolicy.FailoverLevel = 1
$spec.DasConfig.AdmissionControlPolicy = $admissionControlPolicy

# 应用配置
$cluster.ExtensionData.ReconfigureComputeResource($spec, $true)

# 配置虚拟机重启优先级
$vms = Get-VM -Location $cluster
foreach ($vm in $vms) {
    if ($vm.Name -like "*DB*") {
        $restartPriority = "high"
    } elseif ($vm.Name -like "*Web*") {
        $restartPriority = "medium"
    } else {
        $restartPriority = "low"
    }
    
    $vmConfigSpec = New-Object VMware.Vim.VirtualMachineConfigSpec
    $vmConfigSpec.RestartPriority = $restartPriority
    $vm.ExtensionData.ReconfigVM($vmConfigSpec)
}
```

### vSphere DRS配置
```powershell
# DRS自动化配置
$cluster = Get-Cluster "Production Cluster"
$spec = New-Object VMware.Vim.ClusterConfigSpecEx

$spec.DrsConfig = New-Object VMware.Vim.ClusterDrsConfigInfo
$spec.DrsConfig.Enabled = $true
$spec.DrsConfig.DefaultVmBehavior = "fullyAutomated"
$spec.DrsConfig.VmotionRate = 3

# 亲和性规则 - 数据库虚拟机分离
$rule = New-Object VMware.Vim.ClusterAntiAffinityRuleSpec
$rule.Enabled = $true
$rule.Name = "DB-AntiAffinity"
$rule.UserCreated = $true
$rule.Vm = (Get-VM "*DB*").ExtensionData.MoRef

$spec.RulesSpec = @()
$spec.RulesSpec += $rule

$cluster.ExtensionData.ReconfigureComputeResource($spec, $true)
```

## 存储管理

### vSAN配置
```powershell
# 启用vSAN
$cluster = Get-Cluster "Production Cluster"
$vmhosts = Get-VMHost -Location $cluster

# 为每个主机配置vSAN磁盘
foreach ($vmhost in $vmhosts) {
    # 获取可用磁盘
    $disks = Get-ScsiLun -VMHost $vmhost -LunType disk | Where-Object {$_.CanonicalName -like "naa.*" -and $_.Capacity -gt 100}
    
    # 配置缓存盘(SSD)和容量盘(HDD)
    $cacheDisk = $disks | Where-Object {$_.Capacity -lt 1000} | Select-Object -First 1
    $capacityDisks = $disks | Where-Object {$_.Capacity -gt 1000}
    
    # 创建磁盘组
    New-VsanDiskGroup -VMHost $vmhost -SsdCanonicalName $cacheDisk.CanonicalName -DataDiskCanonicalName $capacityDisks.CanonicalName
}

# 启用vSAN集群
Set-VsanClusterConfiguration -Cluster $cluster -VsanEnabled:$true
```

### 存储策略配置
```powershell
# 创建存储策略
$spbm = Get-SpbmStoragePolicy

# 高性能策略
$rules = @()
$rules += New-SpbmRuleSet -Name "VSAN" -AllOfRules @(
    New-SpbmRule -AnyOfTags @(New-SpbmRuleTag -Tag "VSAN.hostFailuresToTolerate" -Values "1"),
    New-SpbmRule -AnyOfTags @(New-SpbmRuleTag -Tag "VSAN.stripeWidth" -Values "2")
)

New-SpbmStoragePolicy -Name "High-Performance" -RuleSet $rules

# 应用存储策略到虚拟机
$vms = Get-VM "*DB*"
foreach ($vm in $vms) {
    Set-SpbmEntityConfiguration -Configuration (Get-SpbmEntityConfiguration $vm) -StoragePolicy (Get-SpbmStoragePolicy "High-Performance")
}
```

## 监控与告警

### vCenter告警配置
```powershell
# 创建自定义告警
$alarmMgr = Get-View AlarmManager
$entity = (Get-Datacenter "Production DC").ExtensionData

# CPU使用率告警
$alarm = New-Object VMware.Vim.AlarmSpec
$alarm.Name = "VM CPU使用率过高"
$alarm.Description = "虚拟机CPU使用率超过80%"
$alarm.Enabled = $true

# 告警表达式
$expression = New-Object VMware.Vim.MetricAlarmExpression
$expression.Metric = New-Object VMware.Vim.PerfMetricId
$expression.Metric.CounterId = 6  # CPU使用率计数器
$expression.Metric.Instance = ""
$expression.Operator = "isAbove"
$expression.Type = "VirtualMachine"
$expression.Yellow = 70
$expression.Red = 80

$alarm.Expression = $expression

# 告警动作
$action = New-Object VMware.Vim.SendEmailAction
$action.ToList = "admin@company.com"
$action.Subject = "vSphere告警: VM CPU使用率过高"
$action.Body = "虚拟机 {targetName} CPU使用率过高"

$alarm.Action = New-Object VMware.Vim.GroupAlarmAction
$alarm.Action.Action = @($action)

$alarmMgr.CreateAlarm($entity, $alarm)
```

### 性能监控脚本
```powershell
# 性能数据收集脚本
function Get-PerformanceMetrics {
    param(
        [string]$vCenterServer,
        [int]$Hours = 24
    )
    
    Connect-VIServer -Server $vCenterServer
    
    $startTime = (Get-Date).AddHours(-$Hours)
    $endTime = Get-Date
    
    # 收集主机性能数据
    $vmhosts = Get-VMHost
    $hostMetrics = @()
    
    foreach ($vmhost in $vmhosts) {
        $cpuStats = Get-Stat -Entity $vmhost -Stat "cpu.usage.average" -Start $startTime -Finish $endTime
        $memStats = Get-Stat -Entity $vmhost -Stat "mem.usage.average" -Start $startTime -Finish $endTime
        
        $hostMetric = [PSCustomObject]@{
            Host = $vmhost.Name
            AvgCPU = [math]::Round(($cpuStats | Measure-Object -Property Value -Average).Average, 2)
            MaxCPU = [math]::Round(($cpuStats | Measure-Object -Property Value -Maximum).Maximum, 2)
            AvgMemory = [math]::Round(($memStats | Measure-Object -Property Value -Average).Average, 2)
            MaxMemory = [math]::Round(($memStats | Measure-Object -Property Value -Maximum).Maximum, 2)
        }
        $hostMetrics += $hostMetric
    }
    
    # 收集虚拟机性能数据
    $vms = Get-VM | Where-Object {$_.PowerState -eq "PoweredOn"}
    $vmMetrics = @()
    
    foreach ($vm in $vms) {
        $cpuStats = Get-Stat -Entity $vm -Stat "cpu.usage.average" -Start $startTime -Finish $endTime
        $memStats = Get-Stat -Entity $vm -Stat "mem.usage.average" -Start $startTime -Finish $endTime
        
        $vmMetric = [PSCustomObject]@{
            VM = $vm.Name
            Host = $vm.VMHost.Name
            AvgCPU = [math]::Round(($cpuStats | Measure-Object -Property Value -Average).Average, 2)
            MaxCPU = [math]::Round(($cpuStats | Measure-Object -Property Value -Maximum).Maximum, 2)
            AvgMemory = [math]::Round(($memStats | Measure-Object -Property Value -Average).Average, 2)
            MaxMemory = [math]::Round(($memStats | Measure-Object -Property Value -Maximum).Maximum, 2)
        }
        $vmMetrics += $vmMetric
    }
    
    return @{
        HostMetrics = $hostMetrics
        VMMetrics = $vmMetrics
    }
}

# 生成性能报告
$metrics = Get-PerformanceMetrics -vCenterServer "vcenter01.company.com" -Hours 24
$metrics.HostMetrics | Export-Csv -Path "HostPerformance-$(Get-Date -Format 'yyyyMMdd').csv" -NoTypeInformation
$metrics.VMMetrics | Export-Csv -Path "VMPerformance-$(Get-Date -Format 'yyyyMMdd').csv" -NoTypeInformation
```

## 备份与恢复

### vSphere Data Protection配置
```bash
# VDP虚拟设备部署配置
# 1. 从vSphere客户端部署VDP OVF模板
# 2. 配置VDP虚拟机规格

# VDP初始配置
# 访问 https://vdp-ip:8543/vdp-configure
# 配置时区、网络、存储

# 创建备份任务
# 使用VDP Web界面或PowerCLI
Add-PSSnapin VmwareVSphereDataProtection

# 连接VDP服务器
Connect-VddServer -Server vdp.company.com -User admin -Password VDP123!

# 创建备份任务
$backupJob = New-VddBackupJob -Name "Daily-VM-Backup" -BackupType Image
Add-VddBackupJobVM -BackupJob $backupJob -VM (Get-VM "WebServer-*")
Set-VddBackupJobSchedule -BackupJob $backupJob -ScheduleType Daily -StartTime "22:00"
```

### Veeam Backup配置
```powershell
# Veeam PowerShell模块
Add-PSSnapin VeeamPSSnapin

# 连接Veeam服务器
Connect-VBRServer -Server veeam.company.com

# 创建备份任务
$server = Get-VBRServer -Name "vcenter01.company.com"
$vms = Find-VBRViEntity -Server $server -Name "WebServer-*"

$job = Add-VBRViBackupJob -Name "Production-VMs" -Entity $vms -BackupRepository (Get-VBRBackupRepository "Default Backup Repository")

# 配置备份策略
Set-VBRJobSchedule -Job $job -Daily -At "23:00"
Set-VBRJobOptions -Job $job -BackupTargetOptions (New-VBRJobTargetOptions -TransformFullToSyntethic:$true)
```

## 故障排查

### 常见问题诊断
```powershell
# vCenter服务检查
Get-Service -ComputerName vcenter01 | Where-Object {$_.Name -like "*vmware*"}

# ESXi主机连接问题
Test-NetConnection -ComputerName 192.168.100.10 -Port 443
Test-NetConnection -ComputerName 192.168.100.10 -Port 902

# 虚拟机性能问题诊断
$vm = Get-VM "WebServer-01"
$vm | Get-Stat -Stat "cpu.ready.summation" -Realtime -MaxSamples 10

# 存储连接问题
$vmhost = Get-VMHost "192.168.100.10"
Get-ScsiLun -VMHost $vmhost | Where-Object {$_.MultipathPolicy -eq "MostRecentlyUsed"}

# 网络连通性测试
$vmhost = Get-VMHost "192.168.100.10"
Get-VMHostNetworkAdapter -VMHost $vmhost | Where-Object {$_.LinkSpeed -eq $null}
```

### 日志分析
```bash
# ESXi日志文件位置
/var/log/vmware.log          # 主机主日志
/var/log/vmkernel.log        # VMkernel日志
/var/log/hostd.log           # 主机守护进程日志
/var/log/vpxa.log            # vCenter代理日志

# 常用日志分析命令
tail -f /var/log/vmware.log | grep ERROR
grep -i "lost network" /var/log/vmkernel.log
zcat /var/log/vmware-*.gz | grep "MAC address"

# vCenter日志位置(Windows)
C:\ProgramData\VMware\vCenterServer\logs\vmware-vpxd\
C:\ProgramData\VMware\vCenterServer\logs\vmware-vws\

# vCenter日志位置(VCSA)
/var/log/vmware/vpxd/
/var/log/vmware/vws/
```

## 总结

vSphere虚拟化就是企业级应用的"定海神针"，虽然成本高但稳定性没得说：

1. **规划为王** - 硬件、网络、存储规划要到位
2. **冗余设计** - 任何单点故障都要有备份方案
3. **自动化** - PowerCLI脚本能省大量重复工作
4. **监控预警** - 性能瓶颈要提前发现
5. **备份策略** - 数据安全是第一要务

这套虚拟化平台搭好了，企业IT基础设施就有了"金钟罩"，虽然投入不少，但那个可靠性值这个价钱。
