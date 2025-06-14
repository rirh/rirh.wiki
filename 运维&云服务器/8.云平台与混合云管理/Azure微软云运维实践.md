# Azure微软云运维实践

> Azure就是微软家的"云上office"，企业级应用的拿手好戏，混合云搞得那叫一个专业。

## 核心服务管理

### 虚拟机管理
```bash
# 安装Azure CLI
curl -sL https://aka.ms/InstallAzureCLIDeb | sudo bash

# 登录Azure
az login

# 虚拟机操作
az vm list --output table
az vm start --resource-group myResourceGroup --name myVM
az vm stop --resource-group myResourceGroup --name myVM
az vm restart --resource-group myResourceGroup --name myVM

# 批量操作脚本
#!/bin/bash
RESOURCE_GROUP="production-rg"

# 获取所有运行中的VM
VMS=$(az vm list -g $RESOURCE_GROUP --query "[?powerState=='VM running'].name" -o tsv)

for vm in $VMS; do
    echo "处理虚拟机: $vm"
    # 创建快照
    az snapshot create \
        --resource-group $RESOURCE_GROUP \
        --source "/subscriptions/xxx/resourceGroups/$RESOURCE_GROUP/providers/Microsoft.Compute/disks/${vm}_OsDisk" \
        --name "${vm}-snapshot-$(date +%Y%m%d)"
done
```

### 存储账户管理
```powershell
# PowerShell脚本管理存储
$resourceGroup = "myResourceGroup"
$storageAccountName = "mystorageaccount"

# 获取存储账户密钥
$storageKey = (Get-AzStorageAccountKey -ResourceGroupName $resourceGroup -Name $storageAccountName)[0].Value

# 创建存储上下文
$ctx = New-AzStorageContext -StorageAccountName $storageAccountName -StorageAccountKey $storageKey

# 上传文件
Set-AzStorageBlobContent -File "C:\temp\myfile.txt" -Container "mycontainer" -Blob "myfile.txt" -Context $ctx

# 设置生命周期策略
$action = Add-AzStorageAccountManagementPolicyAction -BaseBlobAction Delete -DaysAfterModificationGreaterThan 30
$filter = New-AzStorageAccountManagementPolicyFilter -PrefixMatch "logs/"
$rule = New-AzStorageAccountManagementPolicyRule -Name "DeleteOldLogs" -Action $action -Filter $filter
Set-AzStorageAccountManagementPolicy -ResourceGroupName $resourceGroup -AccountName $storageAccountName -Rule $rule
```

### SQL数据库运维
```csharp
using Microsoft.Azure.Management.Sql;
using Microsoft.Azure.Management.Sql.Models;

public class AzureSQLManager
{
    private SqlManagementClient sqlClient;
    
    public async Task BackupDatabase(string resourceGroup, string serverName, string databaseName)
    {
        // 创建数据库导出
        var exportRequest = new ExportRequest
        {
            StorageKeyType = StorageKeyType.StorageAccessKey,
            StorageKey = "storage-key",
            StorageUri = $"https://mystorageaccount.blob.core.windows.net/backups/{databaseName}-{DateTime.Now:yyyyMMdd}.bacpac",
            AdministratorLogin = "sqladmin",
            AdministratorLoginPassword = "password"
        };
        
        await sqlClient.DatabaseExport.BeginExportAsync(resourceGroup, serverName, databaseName, exportRequest);
    }
    
    public async Task ScaleDatabase(string resourceGroup, string serverName, string databaseName, string newTier)
    {
        var updateParams = new Database
        {
            Sku = new Sku { Name = newTier }
        };
        
        await sqlClient.Databases.UpdateAsync(resourceGroup, serverName, databaseName, updateParams);
    }
}
```

## 混合云架构

### Azure Arc管理
```bash
# 安装Azure Arc代理
curl -o install_linux_azcmagent.sh https://aka.ms/azcmagent
sudo bash install_linux_azcmagent.sh

# 连接服务器到Azure Arc
sudo azcmagent connect \
    --resource-group "myResourceGroup" \
    --tenant-id "tenant-id" \
    --location "eastus" \
    --subscription-id "subscription-id"

# 部署扩展
az connectedmachine extension create \
    --machine-name "myserver" \
    --resource-group "myResourceGroup" \
    --name "OmsAgentForLinux" \
    --publisher "Microsoft.EnterpriseCloud.Monitoring" \
    --type "OmsAgentForLinux"
```

### Site-to-Site VPN配置
```bash
# 创建虚拟网络网关
az network vnet-gateway create \
    --resource-group myResourceGroup \
    --name VNet1GW \
    --public-ip-address VNet1GWPIP \
    --vnet VNet1 \
    --gateway-type Vpn \
    --vpn-type RouteBased \
    --sku VpnGw1 \
    --no-wait

# 创建本地网络网关
az network local-gateway create \
    --resource-group myResourceGroup \
    --name Site1 \
    --gateway-ip-address 23.99.221.164 \
    --local-address-prefixes 10.0.0.0/24

# 创建VPN连接
az network vpn-connection create \
    --resource-group myResourceGroup \
    --name VNet1toSite1 \
    --vnet-gateway1 VNet1GW \
    --local-gateway2 Site1 \
    --location eastus \
    --shared-key abc123
```

## 容器与微服务

### AKS集群管理
```bash
# 创建AKS集群
az aks create \
    --resource-group myResourceGroup \
    --name myAKSCluster \
    --node-count 3 \
    --enable-addons monitoring \
    --generate-ssh-keys

# 获取认证信息
az aks get-credentials --resource-group myResourceGroup --name myAKSCluster

# 集群升级
az aks upgrade \
    --resource-group myResourceGroup \
    --name myAKSCluster \
    --kubernetes-version 1.24.0

# 节点池管理
az aks nodepool add \
    --resource-group myResourceGroup \
    --cluster-name myAKSCluster \
    --name gpunodepool \
    --node-count 1 \
    --node-vm-size Standard_NC6
```

### Azure Container Registry
```bash
# 创建容器注册表
az acr create --resource-group myResourceGroup --name myregistry --sku Basic

# 登录注册表
az acr login --name myregistry

# 构建并推送镜像
az acr build --registry myregistry --image myapp:v1 .

# 配置AKS集成
az aks update -n myAKSCluster -g myResourceGroup --attach-acr myregistry
```

## 监控与日志

### Azure Monitor配置
```json
{
    "properties": {
        "description": "CPU使用率告警规则",
        "severity": 2,
        "enabled": true,
        "scopes": [
            "/subscriptions/xxx/resourceGroups/myResourceGroup/providers/Microsoft.Compute/virtualMachines/myVM"
        ],
        "evaluationFrequency": "PT5M",
        "windowSize": "PT15M",
        "criteria": {
            "odata.type": "Microsoft.Azure.Monitor.SingleResourceMultipleMetricCriteria",
            "allOf": [
                {
                    "name": "HighCPU",
                    "metricName": "Percentage CPU",
                    "operator": "GreaterThan",
                    "threshold": 80,
                    "timeAggregation": "Average"
                }
            ]
        },
        "actions": [
            {
                "actionGroupId": "/subscriptions/xxx/resourceGroups/myResourceGroup/providers/microsoft.insights/actionGroups/myActionGroup"
            }
        ]
    }
}
```

### Log Analytics工作区
```kql
// Kusto查询语言示例
// 查询高CPU使用率的虚拟机
Perf
| where ObjectName == "Processor" 
| where CounterName == "% Processor Time"
| where InstanceName == "_Total"
| where TimeGenerated > ago(1h)
| where CounterValue > 80
| summarize avg(CounterValue) by Computer
| sort by avg_CounterValue desc

// 查询应用程序错误日志
AppTraces
| where SeverityLevel >= 3
| where TimeGenerated > ago(24h)
| summarize count() by bin(TimeGenerated, 1h), SeverityLevel
| render timechart

// 网络安全组流量分析
AzureNetworkAnalytics_CL
| where SubType_s == "FlowLog"
| where TimeGenerated > ago(1h)
| extend SourceIP = tostring(split(FlowTuple_s, ",")[0])
| extend DestPort = tostring(split(FlowTuple_s, ",")[4])
| summarize count() by SourceIP, DestPort
| sort by count_ desc
```

## 自动化运维

### ARM模板部署
```json
{
    "$schema": "https://schema.management.azure.com/schemas/2019-04-01/deploymentTemplate.json#",
    "contentVersion": "1.0.0.0",
    "parameters": {
        "vmName": {
            "type": "string",
            "defaultValue": "myVM"
        },
        "vmSize": {
            "type": "string",
            "defaultValue": "Standard_B2s"
        }
    },
    "resources": [
        {
            "type": "Microsoft.Compute/virtualMachines",
            "apiVersion": "2021-03-01",
            "name": "[parameters('vmName')]",
            "location": "[resourceGroup().location]",
            "properties": {
                "hardwareProfile": {
                    "vmSize": "[parameters('vmSize')]"
                },
                "osProfile": {
                    "computerName": "[parameters('vmName')]",
                    "adminUsername": "azureuser",
                    "linuxConfiguration": {
                        "disablePasswordAuthentication": true,
                        "ssh": {
                            "publicKeys": [
                                {
                                    "path": "/home/azureuser/.ssh/authorized_keys",
                                    "keyData": "[variables('sshPublicKey')]"
                                }
                            ]
                        }
                    }
                }
            }
        }
    ]
}
```

### PowerShell自动化
```powershell
# Azure自动化运维脚本
param(
    [string]$ResourceGroupName,
    [string]$SubscriptionId
)

# 连接Azure账户
Connect-AzAccount
Select-AzSubscription -SubscriptionId $SubscriptionId

# 获取资源组中的所有VM
$VMs = Get-AzVM -ResourceGroupName $ResourceGroupName

foreach ($VM in $VMs) {
    Write-Output "处理虚拟机: $($VM.Name)"
    
    # 检查VM状态
    $VMStatus = Get-AzVM -ResourceGroupName $ResourceGroupName -Name $VM.Name -Status
    $PowerState = $VMStatus.Statuses | Where-Object {$_.Code -like "PowerState/*"}
    
    if ($PowerState.Code -eq "PowerState/running") {
        # 创建VM快照
        $SnapshotConfig = New-AzSnapshotConfig -SourceUri $VM.StorageProfile.OsDisk.ManagedDisk.Id -CreateOption Copy -Location $VM.Location
        $SnapshotName = "$($VM.Name)-snapshot-$(Get-Date -Format 'yyyyMMddHHmm')"
        New-AzSnapshot -ResourceGroupName $ResourceGroupName -SnapshotName $SnapshotName -Snapshot $SnapshotConfig
        
        Write-Output "已创建快照: $SnapshotName"
    }
    
    # 检查磁盘使用情况
    $DiskUsage = Invoke-AzVMRunCommand -ResourceGroupName $ResourceGroupName -VMName $VM.Name -CommandId "RunShellScript" -ScriptString "df -h"
    Write-Output "磁盘使用情况: $($DiskUsage.Value[0].Message)"
}

# 清理旧快照
$OldSnapshots = Get-AzSnapshot -ResourceGroupName $ResourceGroupName | Where-Object {$_.TimeCreated -lt (Get-Date).AddDays(-7)}
foreach ($Snapshot in $OldSnapshots) {
    Remove-AzSnapshot -ResourceGroupName $ResourceGroupName -SnapshotName $Snapshot.Name -Force
    Write-Output "已删除旧快照: $($Snapshot.Name)"
}
```

## 成本优化

### Azure Cost Management
```python
from azure.mgmt.consumption import ConsumptionManagementClient
from azure.identity import DefaultAzureCredential

def analyze_costs():
    credential = DefaultAzureCredential()
    client = ConsumptionManagementClient(credential, "subscription-id")
    
    # 获取成本分析
    scope = "/subscriptions/subscription-id"
    usage_details = client.usage_details.list(scope=scope)
    
    cost_by_service = {}
    for usage in usage_details:
        service = usage.consumed_service
        cost = usage.cost
        
        if service in cost_by_service:
            cost_by_service[service] += cost
        else:
            cost_by_service[service] = cost
    
    # 输出高成本服务
    sorted_costs = sorted(cost_by_service.items(), key=lambda x: x[1], reverse=True)
    print("高成本服务分析:")
    for service, cost in sorted_costs[:10]:
        print(f"{service}: ${cost:.2f}")

if __name__ == "__main__":
    analyze_costs()
```

### Reserved Instances推荐
```bash
# 获取RI推荐
az advisor recommendation list --category Cost --output table

# 购买Reserved Instance
az reservations reservation-order purchase \
    --reservation-order-id "order-id" \
    --sku-name "Standard_D2s_v3" \
    --location "eastus" \
    --quantity 2 \
    --term P1Y
```

## 安全管理

### Azure Security Center配置
```bash
# 启用安全中心
az security auto-provisioning-setting update --name default --auto-provision On

# 配置安全联系人
az security contact create \
    --email "security@company.com" \
    --phone "123-456-7890" \
    --alert-notifications-on \
    --alerts-admins-on

# 启用威胁检测
az security atp storage update \
    --resource-group myResourceGroup \
    --storage-account mystorageaccount \
    --is-enabled true
```

### Key Vault密钥管理
```csharp
using Azure.Security.KeyVault.Secrets;
using Azure.Identity;

public class KeyVaultManager
{
    private SecretClient client;
    
    public KeyVaultManager(string vaultUrl)
    {
        client = new SecretClient(new Uri(vaultUrl), new DefaultAzureCredential());
    }
    
    public async Task<string> GetSecretAsync(string secretName)
    {
        KeyVaultSecret secret = await client.GetSecretAsync(secretName);
        return secret.Value;
    }
    
    public async Task SetSecretAsync(string secretName, string secretValue)
    {
        await client.SetSecretAsync(secretName, secretValue);
    }
}
```

## 故障排查

### 诊断工具
```bash
# VM启动诊断
az vm boot-diagnostics enable --resource-group myResourceGroup --name myVM --storage mystorageaccount

# 网络连接故障排查
az network watcher test-connectivity \
    --resource-group NetworkWatcherRG \
    --source-resource myVM1 \
    --dest-resource myVM2 \
    --dest-port 80

# 获取NSG流日志
az network watcher flow-log create \
    --resource-group myResourceGroup \
    --name myFlowLog \
    --nsg myNSG \
    --storage-account mystorageaccount
```

### 性能分析
```powershell
# 获取VM性能计数器
$VMs = Get-AzVM -ResourceGroupName "myResourceGroup"

foreach ($VM in $VMs) {
    $Metrics = Get-AzMetric -ResourceId $VM.Id -MetricName "Percentage CPU" -TimeGrain 00:05:00
    $AvgCPU = ($Metrics.Data | Measure-Object -Property Average -Average).Average
    
    if ($AvgCPU -gt 80) {
        Write-Warning "VM $($VM.Name) CPU使用率过高: $AvgCPU%"
    }
}
```

## 总结

Azure运维其实就是微软那套企业级玩法，稳定可靠但学习成本不低：

1. **混合云强** - 跟本地Windows环境集成度高
2. **企业级** - 安全、合规、权限管理做得细
3. **工具丰富** - CLI、PowerShell、ARM模板样样齐全
4. **监控完善** - Log Analytics、Application Insights很强大
5. **成本控制** - Reserved Instance、Spot Instance省钱利器

记住几个要点：多用自动化，善用监控，成本要算清楚。Azure用好了，企业级应用跑得那叫一个踏实。
