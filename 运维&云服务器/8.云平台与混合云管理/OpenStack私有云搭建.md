# OpenStack私有云搭建

> OpenStack就是私有云界的"开源大拿"，功能齐全、门槛不低，但搞明白了那就是自己家的云平台。

## 环境准备

### 硬件要求
```bash
# 最小化部署（3节点）
控制节点：  16GB RAM + 4Core CPU + 500GB SSD
计算节点1： 32GB RAM + 8Core CPU + 1TB SSD  
计算节点2： 32GB RAM + 8Core CPU + 1TB SSD

# 网络规划
管理网络：  192.168.100.0/24
业务网络：  192.168.200.0/24
存储网络：  192.168.300.0/24
外部网络：  公网IP段
```

### 系统初始化
```bash
#!/bin/bash
# openstack-init.sh

# 关闭防火墙和SELinux
systemctl stop firewalld
systemctl disable firewalld
setenforce 0
sed -i 's/SELINUX=enforcing/SELINUX=disabled/g' /etc/selinux/config

# 配置主机名和hosts
hostnamectl set-hostname controller
cat >> /etc/hosts << EOF
192.168.100.10 controller
192.168.100.11 compute1
192.168.100.12 compute2
EOF

# 配置YUM源
yum install -y centos-release-openstack-train
yum update -y

# 安装基础包
yum install -y python3-openstackclient openstack-selinux
```

## 控制节点部署

### 数据库服务
```bash
# 安装MariaDB
yum install -y mariadb mariadb-server python2-PyMySQL

# 配置MariaDB
cat > /etc/my.cnf.d/openstack.cnf << EOF
[mysqld]
bind-address = 192.168.100.10
default-storage-engine = innodb
innodb_file_per_table = on
max_connections = 4096
collation-server = utf8_general_ci
character-set-server = utf8
EOF

systemctl enable mariadb.service
systemctl start mariadb.service

# 安全配置
mysql_secure_installation

# 创建数据库
mysql -u root -p << EOF
CREATE DATABASE keystone;
GRANT ALL PRIVILEGES ON keystone.* TO 'keystone'@'localhost' IDENTIFIED BY 'keystone123';
GRANT ALL PRIVILEGES ON keystone.* TO 'keystone'@'%' IDENTIFIED BY 'keystone123';

CREATE DATABASE glance;
GRANT ALL PRIVILEGES ON glance.* TO 'glance'@'localhost' IDENTIFIED BY 'glance123';
GRANT ALL PRIVILEGES ON glance.* TO 'glance'@'%' IDENTIFIED BY 'glance123';

CREATE DATABASE nova_api;
CREATE DATABASE nova;
CREATE DATABASE nova_cell0;
GRANT ALL PRIVILEGES ON nova_api.* TO 'nova'@'localhost' IDENTIFIED BY 'nova123';
GRANT ALL PRIVILEGES ON nova_api.* TO 'nova'@'%' IDENTIFIED BY 'nova123';
GRANT ALL PRIVILEGES ON nova.* TO 'nova'@'localhost' IDENTIFIED BY 'nova123';
GRANT ALL PRIVILEGES ON nova.* TO 'nova'@'%' IDENTIFIED BY 'nova123';
GRANT ALL PRIVILEGES ON nova_cell0.* TO 'nova'@'localhost' IDENTIFIED BY 'nova123';
GRANT ALL PRIVILEGES ON nova_cell0.* TO 'nova'@'%' IDENTIFIED BY 'nova123';

CREATE DATABASE neutron;
GRANT ALL PRIVILEGES ON neutron.* TO 'neutron'@'localhost' IDENTIFIED BY 'neutron123';
GRANT ALL PRIVILEGES ON neutron.* TO 'neutron'@'%' IDENTIFIED BY 'neutron123';
EOF
```

### 消息队列
```bash
# 安装RabbitMQ
yum install -y rabbitmq-server

systemctl enable rabbitmq-server.service
systemctl start rabbitmq-server.service

# 创建用户
rabbitmqctl add_user openstack openstack123
rabbitmqctl set_permissions openstack ".*" ".*" ".*"
```

### Keystone身份服务
```bash
# 安装Keystone
yum install -y openstack-keystone httpd mod_wsgi

# 配置Keystone
cp /etc/keystone/keystone.conf /etc/keystone/keystone.conf.bak
cat > /etc/keystone/keystone.conf << EOF
[database]
connection = mysql+pymysql://keystone:keystone123@controller/keystone

[token]
provider = fernet
EOF

# 同步数据库
su -s /bin/sh -c "keystone-manage db_sync" keystone

# 初始化Fernet密钥
keystone-manage fernet_setup --keystone-user keystone --keystone-group keystone
keystone-manage credential_setup --keystone-user keystone --keystone-group keystone

# 引导服务
keystone-manage bootstrap --bootstrap-password admin123 \
  --bootstrap-admin-url http://controller:5000/v3/ \
  --bootstrap-internal-url http://controller:5000/v3/ \
  --bootstrap-public-url http://controller:5000/v3/ \
  --bootstrap-region-id RegionOne

# 配置Apache
echo "ServerName controller" >> /etc/httpd/conf/httpd.conf
ln -s /usr/share/keystone/wsgi-keystone.conf /etc/httpd/conf.d/

systemctl enable httpd.service
systemctl start httpd.service
```

### Glance镜像服务
```bash
# 创建Glance用户和服务
openstack user create --domain default --password glance123 glance
openstack role add --project service --user glance admin
openstack service create --name glance --description "OpenStack Image" image

openstack endpoint create --region RegionOne image public http://controller:9292
openstack endpoint create --region RegionOne image internal http://controller:9292
openstack endpoint create --region RegionOne image admin http://controller:9292

# 安装Glance
yum install -y openstack-glance

# 配置Glance
cat > /etc/glance/glance-api.conf << EOF
[database]
connection = mysql+pymysql://glance:glance123@controller/glance

[keystone_authtoken]
www_authenticate_uri = http://controller:5000
auth_url = http://controller:5000
memcached_servers = controller:11211
auth_type = password
project_domain_name = Default
user_domain_name = Default
project_name = service
username = glance
password = glance123

[paste_deploy]
flavor = keystone

[glance_store]
stores = file,http
default_store = file
filesystem_store_datadir = /var/lib/glance/images/
EOF

# 同步数据库
su -s /bin/sh -c "glance-manage db_sync" glance

systemctl enable openstack-glance-api.service
systemctl start openstack-glance-api.service
```

## 计算节点部署

### Nova计算服务
```bash
# 控制节点Nova配置
yum install -y openstack-nova-api openstack-nova-conductor \
  openstack-nova-novncproxy openstack-nova-scheduler

cat > /etc/nova/nova.conf << EOF
[api_database]
connection = mysql+pymysql://nova:nova123@controller/nova_api

[database]
connection = mysql+pymysql://nova:nova123@controller/nova

[DEFAULT]
transport_url = rabbit://openstack:openstack123@controller:5672/
my_ip = 192.168.100.10
use_neutron = true
firewall_driver = nova.virt.firewall.NoopFirewallDriver

[api]
auth_strategy = keystone

[keystone_authtoken]
www_authenticate_uri = http://controller:5000/
auth_url = http://controller:5000/
memcached_servers = controller:11211
auth_type = password
project_domain_name = Default
user_domain_name = Default
project_name = service
username = nova
password = nova123

[vnc]
enabled = true
server_listen = $my_ip
server_proxyclient_address = $my_ip

[glance]
api_servers = http://controller:9292

[oslo_concurrency]
lock_path = /var/lib/nova/tmp

[placement]
region_name = RegionOne
project_domain_name = Default
project_name = service
auth_type = password
user_domain_name = Default
auth_url = http://controller:5000/v3
username = placement
password = placement123
EOF

# 同步数据库
su -s /bin/sh -c "nova-manage api_db sync" nova
su -s /bin/sh -c "nova-manage cell_v2 map_cell0" nova
su -s /bin/sh -c "nova-manage cell_v2 create_cell --name=cell1 --verbose" nova
su -s /bin/sh -c "nova-manage db sync" nova

# 启动服务
systemctl enable openstack-nova-api.service \
  openstack-nova-scheduler.service openstack-nova-conductor.service \
  openstack-nova-novncproxy.service

systemctl start openstack-nova-api.service \
  openstack-nova-scheduler.service openstack-nova-conductor.service \
  openstack-nova-novncproxy.service
```

### 计算节点配置
```bash
# 在compute1、compute2节点执行
yum install -y openstack-nova-compute

cat > /etc/nova/nova.conf << EOF
[DEFAULT]
enabled_apis = osapi_compute,metadata
transport_url = rabbit://openstack:openstack123@controller
my_ip = 192.168.100.11  # compute2改为192.168.100.12
use_neutron = true
firewall_driver = nova.virt.firewall.NoopFirewallDriver

[api]
auth_strategy = keystone

[keystone_authtoken]
www_authenticate_uri = http://controller:5000/
auth_url = http://controller:5000/
memcached_servers = controller:11211
auth_type = password
project_domain_name = Default
user_domain_name = Default
project_name = service
username = nova
password = nova123

[vnc]
enabled = true
server_listen = 0.0.0.0
server_proxyclient_address = $my_ip
novncproxy_base_url = http://192.168.100.10:6080/vnc_auto.html

[glance]
api_servers = http://controller:9292

[oslo_concurrency]
lock_path = /var/lib/nova/tmp

[libvirt]
virt_type = qemu  # 如果支持KVM改为kvm
EOF

systemctl enable libvirtd.service openstack-nova-compute.service
systemctl start libvirtd.service openstack-nova-compute.service

# 在控制节点发现计算节点
openstack compute service list --service nova-compute
nova-manage cell_v2 discover_hosts --verbose
```

## 网络服务配置

### Neutron网络服务
```bash
# 控制节点安装
yum install -y openstack-neutron openstack-neutron-ml2 \
  openstack-neutron-linuxbridge ebtables

cat > /etc/neutron/neutron.conf << EOF
[database]
connection = mysql+pymysql://neutron:neutron123@controller/neutron

[DEFAULT]
core_plugin = ml2
service_plugins = router
transport_url = rabbit://openstack:openstack123@controller
auth_strategy = keystone
notify_nova_on_port_status_changes = true
notify_nova_on_port_data_changes = true

[keystone_authtoken]
www_authenticate_uri = http://controller:5000
auth_url = http://controller:5000
memcached_servers = controller:11211
auth_type = password
project_domain_name = default
user_domain_name = default
project_name = service
username = neutron
password = neutron123

[nova]
auth_url = http://controller:5000
auth_type = password
project_domain_name = default
user_domain_name = default
region_name = RegionOne
project_name = service
username = nova
password = nova123

[oslo_concurrency]
lock_path = /var/lib/neutron/tmp
EOF

# ML2插件配置
cat > /etc/neutron/plugins/ml2/ml2_conf.ini << EOF
[ml2]
type_drivers = flat,vlan,vxlan
tenant_network_types = vxlan
mechanism_drivers = linuxbridge,l2population
extension_drivers = port_security

[ml2_type_flat]
flat_networks = provider

[ml2_type_vxlan]
vni_ranges = 1:1000

[securitygroup]
enable_ipset = true
EOF

# Linux网桥配置
cat > /etc/neutron/plugins/ml2/linuxbridge_agent.ini << EOF
[linux_bridge]
physical_interface_mappings = provider:eth1

[vxlan]
enable_vxlan = true
local_ip = 192.168.100.10
l2_population = true

[securitygroup]
enable_security_group = true
firewall_driver = neutron.agent.linux.iptables_firewall.IptablesFirewallDriver
EOF

# 同步数据库
su -s /bin/sh -c "neutron-db-manage --config-file /etc/neutron/neutron.conf \
  --config-file /etc/neutron/plugins/ml2/ml2_conf.ini upgrade head" neutron

# 启动服务
systemctl enable neutron-server.service \
  neutron-linuxbridge-agent.service neutron-dhcp-agent.service \
  neutron-metadata-agent.service neutron-l3-agent.service

systemctl start neutron-server.service \
  neutron-linuxbridge-agent.service neutron-dhcp-agent.service \
  neutron-metadata-agent.service neutron-l3-agent.service
```

## 存储服务

### Cinder块存储
```bash
# 安装Cinder
yum install -y openstack-cinder targetcli python-keystone

# 创建LVM卷组
pvcreate /dev/sdb
vgcreate cinder-volumes /dev/sdb

cat > /etc/cinder/cinder.conf << EOF
[database]
connection = mysql+pymysql://cinder:cinder123@controller/cinder

[DEFAULT]
transport_url = rabbit://openstack:openstack123@controller
auth_strategy = keystone
my_ip = 192.168.100.10
enabled_backends = lvm
glance_api_servers = http://controller:9292

[keystone_authtoken]
www_authenticate_uri = http://controller:5000
auth_url = http://controller:5000
memcached_servers = controller:11211
auth_type = password
project_domain_name = default
user_domain_name = default
project_name = service
username = cinder
password = cinder123

[lvm]
volume_driver = cinder.volume.drivers.lvm.LVMVolumeDriver
volume_group = cinder-volumes
target_protocol = iscsi
target_helper = lioadm

[oslo_concurrency]
lock_path = /var/lib/cinder/tmp
EOF

# 同步数据库
su -s /bin/sh -c "cinder-manage db sync" cinder

systemctl enable openstack-cinder-api.service openstack-cinder-volume.service \
  openstack-cinder-scheduler.service target.service

systemctl start openstack-cinder-api.service openstack-cinder-volume.service \
  openstack-cinder-scheduler.service target.service
```

## 监控与运维

### Heat编排服务
```bash
# 安装Heat
yum install -y openstack-heat-api openstack-heat-api-cfn \
  openstack-heat-engine

cat > /etc/heat/heat.conf << EOF
[database]
connection = mysql+pymysql://heat:heat123@controller/heat

[DEFAULT]
transport_url = rabbit://openstack:openstack123@controller
heat_metadata_server_url = http://controller:8000
heat_waitcondition_server_url = http://controller:8000/v1/waitcondition
stack_domain_admin = heat_domain_admin
stack_domain_admin_password = heat123
stack_user_domain_name = heat

[keystone_authtoken]
www_authenticate_uri = http://controller:5000
auth_url = http://controller:5000
memcached_servers = controller:11211
auth_type = password
project_domain_name = default
user_domain_name = default
project_name = service
username = heat
password = heat123

[trustee]
auth_type = password
auth_url = http://controller:5000
username = heat
password = heat123
user_domain_name = default

[clients_keystone]
auth_uri = http://controller:5000

[oslo_concurrency]
lock_path = /var/lib/heat/tmp
EOF

# 同步数据库并启动服务
su -s /bin/sh -c "heat-manage db_sync" heat

systemctl enable openstack-heat-api.service \
  openstack-heat-api-cfn.service openstack-heat-engine.service

systemctl start openstack-heat-api.service \
  openstack-heat-api-cfn.service openstack-heat-engine.service
```

### OpenStack监控
```bash
#!/bin/bash
# openstack-monitor.sh

# 检查服务状态
check_services() {
    echo "=== OpenStack服务状态检查 ==="
    
    # 检查数据库
    systemctl is-active mariadb || echo "MariaDB服务异常"
    
    # 检查消息队列
    systemctl is-active rabbitmq-server || echo "RabbitMQ服务异常"
    
    # 检查核心服务
    services=(
        "httpd"
        "openstack-glance-api"
        "openstack-nova-api"
        "openstack-nova-scheduler"
        "openstack-nova-conductor"
        "neutron-server"
        "openstack-cinder-api"
    )
    
    for service in "${services[@]}"; do
        systemctl is-active $service || echo "$service 服务异常"
    done
}

# 检查资源使用情况
check_resources() {
    echo "=== 资源使用情况 ==="
    
    # 计算资源
    openstack hypervisor stats show
    
    # 存储资源
    openstack volume service list
    
    # 网络资源
    openstack network agent list
}

# 检查实例状态
check_instances() {
    echo "=== 实例状态检查 ==="
    
    # 错误状态的实例
    openstack server list --status ERROR
    
    # 长时间处于BUILD状态的实例
    openstack server list --status BUILD
}

# 性能监控
performance_monitor() {
    echo "=== 性能监控 ==="
    
    # CPU和内存使用率
    top -bn1 | grep "Cpu\|Mem"
    
    # 磁盘IO
    iostat -x 1 1
    
    # 网络流量
    sar -n DEV 1 1
}

# 日志分析
analyze_logs() {
    echo "=== 日志分析 ==="
    
    # 检查错误日志
    tail -n 50 /var/log/nova/nova-api.log | grep ERROR
    tail -n 50 /var/log/neutron/server.log | grep ERROR
    tail -n 50 /var/log/glance/api.log | grep ERROR
}

# 主函数
main() {
    check_services
    check_resources
    check_instances
    performance_monitor
    analyze_logs
}

main "$@"
```

## 故障排查

### 常见问题解决
```bash
# 实例启动失败排查
nova show <instance-id>
nova console-log <instance-id>

# 网络连通性问题
neutron port-list --device-id <instance-id>
neutron security-group-rule-list

# 存储问题排查
cinder service-list
cinder list --all-tenants

# 数据库连接问题
mysql -h controller -u nova -p nova

# 消息队列问题
rabbitmqctl list_queues
rabbitmqctl cluster_status
```

### 性能优化
```bash
# MySQL优化
cat >> /etc/my.cnf.d/openstack.cnf << EOF
[mysqld]
max_connections = 8192
innodb_buffer_pool_size = 8G
innodb_log_file_size = 512M
innodb_flush_log_at_trx_commit = 2
query_cache_type = 1
query_cache_size = 512M
EOF

# RabbitMQ优化
cat >> /etc/rabbitmq/rabbitmq.conf << EOF
vm_memory_high_watermark.absolute = 4GB
disk_free_limit.absolute = 10GB
cluster_partition_handling = autoheal
EOF

# Nova计算节点优化
cat >> /etc/nova/nova.conf << EOF
[DEFAULT]
cpu_allocation_ratio = 16.0
ram_allocation_ratio = 1.5
disk_allocation_ratio = 1.0

[libvirt]
cpu_mode = host-passthrough
virt_type = kvm
EOF
```

## 总结

OpenStack搭建就是个细致活，每个组件都得配置到位：

1. **规划先行** - 网络、存储、计算资源要提前规划好
2. **组件理解** - Keystone、Nova、Neutron、Glance关系要搞清楚
3. **配置细致** - 配置文件一个参数都不能错
4. **监控到位** - 服务状态、资源使用要实时监控
5. **故障预案** - 常见问题处理流程要熟悉

这套私有云搭起来，企业就有了自己的"云计算平台"，虽然折腾，但控制权在自己手里，那感觉不一样。
