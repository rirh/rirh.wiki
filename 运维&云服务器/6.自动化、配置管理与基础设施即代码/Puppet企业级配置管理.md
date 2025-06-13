# Puppet企业级配置管理

> 话说这Puppet啊，就像相声界的老规矩，一板一眼，规规矩矩。今天咱就聊聊怎么用Puppet把企业环境管理得像军队一样整齐，让每台服务器都按照标准来。

## 企业级架构设计

### Puppet Server集群部署
企业环境不能开玩笑，高可用是必须的：

```bash
#!/bin/bash
# Puppet企业级集群部署脚本 - 严肃认真的那种

# 环境检查与准备
prepare_environment() {
    echo "准备Puppet企业环境，就像搭建正规剧场"
    
    # 检查系统要求
    check_system_requirements() {
        echo "检查系统要求"
        
        # 检查内存（Puppet Server需要至少4GB）
        memory_gb=$(free -g | awk '/^Mem:/{print $2}')
        if [ $memory_gb -lt 4 ]; then
            echo "警告：内存不足4GB，Puppet Server可能运行缓慢"
        fi
        
        # 检查Java版本
        if ! java -version 2>&1 | grep -q "openjdk version \"11"; then
            echo "安装OpenJDK 11"
            if [ -f /etc/redhat-release ]; then
                yum install -y java-11-openjdk java-11-openjdk-devel
            else
                apt update && apt install -y openjdk-11-jdk
            fi
        fi
        
        # 检查时间同步
        if ! systemctl is-active chronyd &>/dev/null && ! systemctl is-active ntp &>/dev/null; then
            echo "时间同步服务未运行，这可能导致证书问题"
            return 1
        fi
        
        echo "系统要求检查完成"
    }
    
    # 配置主机名和DNS
    setup_hostname_dns() {
        local puppet_server_fqdn=$1
        
        echo "配置主机名和DNS"
        
        # 设置主机名
        hostnamectl set-hostname $puppet_server_fqdn
        
        # 配置/etc/hosts
        cat >> /etc/hosts << EOF

# Puppet集群配置
$(hostname -I | awk '{print $1}') $puppet_server_fqdn puppet
EOF
        
        echo "主机名配置完成: $puppet_server_fqdn"
    }
    
    check_system_requirements
    setup_hostname_dns "$1"
}

# 安装Puppet Server
install_puppet_server() {
    echo "安装Puppet Server，就像培养主持人"
    
    local server_memory=${1:-2g}  # 默认2GB内存
    
    # 添加Puppet仓库
    add_puppet_repository() {
        if [ -f /etc/redhat-release ]; then
            # CentOS/RHEL
            rpm -Uvh https://yum.puppet.com/puppet7-release-el-$(rpm -E %{rhel}).noarch.rpm
            yum makecache
        else
            # Ubuntu/Debian
            wget https://apt.puppet.com/puppet7-release-$(lsb_release -cs).deb
            dpkg -i puppet7-release-$(lsb_release -cs).deb
            apt update
        fi
    }
    
    # 安装软件包
    install_packages() {
        if [ -f /etc/redhat-release ]; then
            yum install -y puppetserver puppet-agent
        else
            apt install -y puppetserver puppet-agent
        fi
    }
    
    # 配置Puppet Server
    configure_puppet_server() {
        echo "配置Puppet Server"
        
        # JVM内存配置
        sed -i "s/-Xms2g/-Xms${server_memory}/" /etc/sysconfig/puppetserver
        sed -i "s/-Xmx2g/-Xmx${server_memory}/" /etc/sysconfig/puppetserver
        
        # 主配置文件
        cat > /etc/puppetlabs/puppet/puppet.conf << 'EOF'
[main]
    # 证书相关
    certname = puppet.company.com
    server = puppet.company.com
    environment = production
    runinterval = 30m
    
    # 日志配置
    logdir = /var/log/puppetlabs/puppet
    vardir = /opt/puppetlabs/puppet/var
    ssldir = /etc/puppetlabs/puppet/ssl
    rundir = /var/run/puppetlabs
    factpath = $vardir/lib/facter
    
    # 环境配置
    environmentpath = /etc/puppetlabs/code/environments
    basemodulepath = /etc/puppetlabs/code/modules:/opt/puppetlabs/puppet/modules
    
    # 性能优化
    environment_timeout = unlimited
    
[master]
    # CA配置
    ca = true
    ca_ttl = 5y
    
    # 证书过期时间
    ca_lifetime = 5y
    cert_lifetime = 5y
    
    # 网络配置
    bindaddress = 0.0.0.0
    masterport = 8140
    
    # 报告处理器
    reports = store,puppetdb
    
    # 自动签名（仅开发环境）
    # autosign = /etc/puppetlabs/puppet/autosign.conf

[agent]
    # Agent配置
    server = puppet.company.com
    environment = production
    runinterval = 30m
    
    # 报告配置
    report = true
    
    # 插件同步
    pluginsync = true
EOF

        # 创建目录结构
        mkdir -p /etc/puppetlabs/code/environments/{production,staging,development}/{manifests,modules,data}
        mkdir -p /etc/puppetlabs/code/modules
        
        # 主manifest文件
        cat > /etc/puppetlabs/code/environments/production/manifests/site.pp << 'EOF'
# 主manifest文件 - 就像总导演的剧本

# 默认node配置
node default {
    # 包含基础类
    include ::base
    include ::security
    include ::monitoring
}

# Web服务器节点
node /^web\d+\.company\.com$/ {
    include ::base
    include ::security
    include ::monitoring
    include ::webserver
    include ::nginx
}

# 数据库服务器节点
node /^db\d+\.company\.com$/ {
    include ::base
    include ::security
    include ::monitoring
    include ::database
    include ::mysql
}

# 负载均衡器节点
node /^lb\d+\.company\.com$/ {
    include ::base
    include ::security
    include ::monitoring
    include ::loadbalancer
    include ::haproxy
}
EOF

        # 环境配置
        cat > /etc/puppetlabs/code/environments/production/environment.conf << 'EOF'
# 生产环境配置
modulepath = modules:$basemodulepath
environment_timeout = unlimited
EOF

        echo "Puppet Server配置完成"
    }
    
    add_puppet_repository
    install_packages
    configure_puppet_server
    
    # 启动服务
    systemctl enable puppetserver
    systemctl start puppetserver
    
    echo "Puppet Server安装完成，内存配置: $server_memory"
}

# 安装PuppetDB
install_puppetdb() {
    echo "安装PuppetDB，数据库是核心"
    
    # 安装PostgreSQL
    install_postgresql() {
        if [ -f /etc/redhat-release ]; then
            yum install -y postgresql-server postgresql
            postgresql-setup initdb
        else
            apt install -y postgresql postgresql-contrib
        fi
        
        systemctl enable postgresql
        systemctl start postgresql
        
        # 创建PuppetDB数据库
        sudo -u postgres createuser -s puppetdb
        sudo -u postgres createdb -O puppetdb puppetdb
        
        # 配置PostgreSQL
        PG_VERSION=$(sudo -u postgres psql -t -c "SELECT version();" | grep -oP '\d+\.\d+')
        PG_CONFIG_DIR="/var/lib/pgsql/$PG_VERSION/data"
        
        if [ -d "/etc/postgresql/$PG_VERSION/main" ]; then
            PG_CONFIG_DIR="/etc/postgresql/$PG_VERSION/main"
        fi
        
        # 更新pg_hba.conf
        cat >> $PG_CONFIG_DIR/pg_hba.conf << 'EOF'
# PuppetDB配置
local   puppetdb   puppetdb                 md5
host    puppetdb   puppetdb   127.0.0.1/32  md5
host    puppetdb   puppetdb   ::1/128       md5
EOF
        
        systemctl restart postgresql
    }
    
    # 安装PuppetDB
    install_puppetdb_package() {
        if [ -f /etc/redhat-release ]; then
            yum install -y puppetdb puppetdb-termini
        else
            apt install -y puppetdb puppetdb-termini
        fi
    }
    
    # 配置PuppetDB
    configure_puppetdb() {
        # 数据库配置
        cat > /etc/puppetlabs/puppetdb/conf.d/database.ini << 'EOF'
[database]
classname = org.postgresql.Driver
subprotocol = postgresql
subname = //127.0.0.1:5432/puppetdb
username = puppetdb
password = puppetdb_password
EOF

        # 主配置
        cat > /etc/puppetlabs/puppetdb/conf.d/config.ini << 'EOF'
[global]
vardir = /opt/puppetlabs/server/data/puppetdb
logging-config = /etc/puppetlabs/puppetdb/logback.xml

[command-processing]
threads = 4
store-usage = 90
temp-usage = 90

[database]
gc-interval = 60
report-ttl = 14d
resource-events-ttl = 14d
facts-ttl = 7d
nodes-ttl = 7d

[jetty]
host = 0.0.0.0
port = 8080
ssl-host = 0.0.0.0
ssl-port = 8081
ssl-key = /etc/puppetlabs/puppetdb/ssl/private.pem
ssl-cert = /etc/puppetlabs/puppetdb/ssl/public.pem
ssl-ca-cert = /etc/puppetlabs/puppetdb/ssl/ca.pem
EOF

        # 更新Puppet Server配置
        cat >> /etc/puppetlabs/puppet/puppet.conf << 'EOF'

[master]
storeconfigs = true
storeconfigs_backend = puppetdb
EOF

        # PuppetDB路由配置
        cat > /etc/puppetlabs/puppet/puppetdb.conf << 'EOF'
[main]
server_urls = https://puppet.company.com:8081
soft_write_failure = false
EOF

        cat > /etc/puppetlabs/puppet/routes.yaml << 'EOF'
master:
  facts:
    terminus: puppetdb
    cache: yaml
EOF
    }
    
    install_postgresql
    install_puppetdb_package
    configure_puppetdb
    
    # 启动服务
    systemctl enable puppetdb
    systemctl start puppetdb
    
    # 重启Puppet Server
    systemctl restart puppetserver
    
    echo "PuppetDB安装配置完成"
}

# 安装Puppet Agent
install_puppet_agent() {
    echo "安装Puppet Agent，演员要听指挥"
    
    local puppet_server=$1
    local agent_environment=${2:-production}
    
    if [ -z "$puppet_server" ]; then
        echo "请提供Puppet Server地址"
        exit 1
    fi
    
    # 添加仓库并安装
    if [ -f /etc/redhat-release ]; then
        rpm -Uvh https://yum.puppet.com/puppet7-release-el-$(rpm -E %{rhel}).noarch.rpm
        yum install -y puppet-agent
    else
        wget https://apt.puppet.com/puppet7-release-$(lsb_release -cs).deb
        dpkg -i puppet7-release-$(lsb_release -cs).deb
        apt update && apt install -y puppet-agent
    fi
    
    # 配置Agent
    cat > /etc/puppetlabs/puppet/puppet.conf << EOF
[main]
    certname = $(hostname -f)
    server = $puppet_server
    environment = $agent_environment
    runinterval = 30m
    
    # 日志配置
    logdir = /var/log/puppetlabs/puppet
    vardir = /opt/puppetlabs/puppet/var
    ssldir = /etc/puppetlabs/puppet/ssl
    rundir = /var/run/puppetlabs
    factpath = \$vardir/lib/facter
    
[agent]
    # Agent配置
    server = $puppet_server
    environment = $agent_environment
    runinterval = 30m
    
    # 报告配置
    report = true
    
    # 插件同步
    pluginsync = true
    
    # 等待证书签名
    waitforcert = 60
EOF

    # 启动服务
    systemctl enable puppet
    systemctl start puppet
    
    echo "Puppet Agent安装完成"
    echo "请在Puppet Server上签名此节点的证书："
    echo "puppetserver ca sign --certname $(hostname -f)"
}

# 主函数
main() {
    echo "开始部署Puppet企业级集群"
    
    case "$1" in
        "prepare")
            prepare_environment "$2"
            ;;
        "server")
            install_puppet_server "$2"
            ;;
        "puppetdb")
            install_puppetdb
            ;;
        "agent")
            install_puppet_agent "$2" "$3"
            ;;
        "full")
            prepare_environment "puppet.company.com"
            install_puppet_server "4g"
            install_puppetdb
            ;;
        *)
            echo "用法: $0 {prepare|server|puppetdb|agent|full} [参数]"
            echo "prepare <fqdn>: 准备环境"
            echo "server [memory]: 安装Puppet Server"
            echo "puppetdb: 安装PuppetDB"
            echo "agent <server> [environment]: 安装Puppet Agent"
            echo "full: 完整安装（Server+PuppetDB）"
            ;;
    esac
}

main "$@"
```

## 模块化开发

### 基础系统模块
企业级的模块要规范化，就像标准化的表演套路：

```puppet
# modules/base/manifests/init.pp
# 基础系统模块 - 所有节点的基础配置

class base {
  # 包含子类
  include ::base::packages
  include ::base::users
  include ::base::ssh
  include ::base::ntp
  include ::base::logrotate
  include ::base::monitoring
  
  # 设置资源执行顺序
  Class['::base::packages'] ->
  Class['::base::users'] ->
  Class['::base::ssh'] ->
  Class['::base::ntp'] ->
  Class['::base::logrotate'] ->
  Class['::base::monitoring']
}

# modules/base/manifests/packages.pp
class base::packages {
  # 根据操作系统选择不同的包
  case $::osfamily {
    'RedHat': {
      $packages = [
        'epel-release',
        'vim-enhanced',
        'git',
        'curl',
        'wget',
        'htop',
        'tree',
        'unzip',
        'yum-utils',
        'bind-utils',
        'net-tools',
        'tcpdump',
        'strace',
        'lsof'
      ]
    }
    'Debian': {
      $packages = [
        'vim',
        'git',
        'curl',
        'wget',
        'htop',
        'tree',
        'unzip',
        'apt-transport-https',
        'ca-certificates',
        'gnupg',
        'lsb-release',
        'dnsutils',
        'net-tools',
        'tcpdump',
        'strace',
        'lsof'
      ]
    }
    default: {
      fail("不支持的操作系统: ${::osfamily}")
    }
  }
  
  # 确保包已安装
  package { $packages:
    ensure => 'installed',
  }
  
  # 更新包索引（Debian系列）
  if $::osfamily == 'Debian' {
    exec { 'apt-update':
      command     => '/usr/bin/apt update',
      refreshonly => true,
      before      => Package[$packages],
    }
  }
}

# modules/base/manifests/users.pp
class base::users {
  # 创建运维用户
  user { 'ops':
    ensure     => 'present',
    uid        => '1001',
    gid        => '1001',
    home       => '/home/ops',
    shell      => '/bin/bash',
    managehome => true,
    groups     => $::osfamily ? {
      'RedHat' => ['wheel'],
      'Debian' => ['sudo'],
      default  => [],
    },
    require    => Group['ops'],
  }
  
  group { 'ops':
    ensure => 'present',
    gid    => '1001',
  }
  
  # SSH目录和密钥
  file { '/home/ops/.ssh':
    ensure  => 'directory',
    owner   => 'ops',
    group   => 'ops',
    mode    => '0700',
    require => User['ops'],
  }
  
  # 从Hiera获取SSH公钥
  $ssh_keys = lookup('base::users::ops::ssh_keys', Array[String], 'deep', [])
  
  if !empty($ssh_keys) {
    file { '/home/ops/.ssh/authorized_keys':
      ensure  => 'file',
      owner   => 'ops',
      group   => 'ops',
      mode    => '0600',
      content => join($ssh_keys, "\n"),
      require => File['/home/ops/.ssh'],
    }
  }
  
  # sudo权限
  file { '/etc/sudoers.d/ops':
    ensure  => 'file',
    owner   => 'root',
    group   => 'root',
    mode    => '0440',
    content => "ops ALL=(ALL) NOPASSWD:ALL\n",
  }
  
  # 删除不需要的用户
  $absent_users = lookup('base::users::absent', Array[String], 'deep', [])
  
  user { $absent_users:
    ensure => 'absent',
  }
}

# modules/base/manifests/ssh.pp
class base::ssh {
  # SSH服务配置
  package { 'openssh-server':
    ensure => 'installed',
  }
  
  service { 'sshd':
    ensure  => 'running',
    enable  => true,
    require => Package['openssh-server'],
  }
  
  # SSH配置文件
  file { '/etc/ssh/sshd_config':
    ensure  => 'file',
    owner   => 'root',
    group   => 'root',
    mode    => '0600',
    content => template('base/sshd_config.erb'),
    notify  => Service['sshd'],
    require => Package['openssh-server'],
  }
  
  # 客户端配置
  file { '/etc/ssh/ssh_config':
    ensure  => 'file',
    owner   => 'root',
    group   => 'root',
    mode    => '0644',
    content => template('base/ssh_config.erb'),
    require => Package['openssh-server'],
  }
}

# modules/base/manifests/ntp.pp
class base::ntp {
  # 根据操作系统选择NTP服务
  case $::osfamily {
    'RedHat': {
      if versioncmp($::operatingsystemmajrelease, '7') >= 0 {
        $ntp_service = 'chronyd'
        $ntp_package = 'chrony'
        $ntp_config = '/etc/chrony.conf'
      } else {
        $ntp_service = 'ntpd'
        $ntp_package = 'ntp'
        $ntp_config = '/etc/ntp.conf'
      }
    }
    'Debian': {
      $ntp_service = 'ntp'
      $ntp_package = 'ntp'
      $ntp_config = '/etc/ntp.conf'
    }
    default: {
      fail("不支持的操作系统: ${::osfamily}")
    }
  }
  
  package { $ntp_package:
    ensure => 'installed',
  }
  
  service { $ntp_service:
    ensure  => 'running',
    enable  => true,
    require => Package[$ntp_package],
  }
  
  # NTP配置
  file { $ntp_config:
    ensure  => 'file',
    owner   => 'root',
    group   => 'root',
    mode    => '0644',
    content => template("base/${ntp_package}.conf.erb"),
    notify  => Service[$ntp_service],
    require => Package[$ntp_package],
  }
  
  # 时区设置
  $timezone = lookup('base::timezone', String, 'first', 'Asia/Shanghai')
  
  file { '/etc/localtime':
    ensure => 'link',
    target => "/usr/share/zoneinfo/${timezone}",
  }
}

# modules/base/manifests/logrotate.pp
class base::logrotate {
  package { 'logrotate':
    ensure => 'installed',
  }
  
  # 自定义日志轮转配置
  file { '/etc/logrotate.d/puppet-custom':
    ensure  => 'file',
    owner   => 'root',
    group   => 'root',
    mode    => '0644',
    content => template('base/logrotate.erb'),
    require => Package['logrotate'],
  }
  
  # 定时任务
  cron { 'logrotate':
    ensure  => 'present',
    command => '/usr/sbin/logrotate /etc/logrotate.conf',
    user    => 'root',
    hour    => '2',
    minute  => '30',
    require => Package['logrotate'],
  }
}

# modules/base/manifests/monitoring.pp
class base::monitoring {
  # 只有在启用监控时才安装
  if lookup('monitoring::enabled', Boolean, 'first', false) {
    include ::base::monitoring::node_exporter
  }
}

class base::monitoring::node_exporter {
  $version = lookup('monitoring::node_exporter::version', String, 'first', '1.3.1')
  $port = lookup('monitoring::node_exporter::port', Integer, 'first', 9100)
  
  # 创建用户
  user { 'node_exporter':
    ensure     => 'present',
    system     => true,
    shell      => '/bin/false',
    home       => '/var/lib/node_exporter',
    managehome => false,
  }
  
  # 下载和安装
  archive { "/tmp/node_exporter-${version}.linux-amd64.tar.gz":
    ensure       => 'present',
    source       => "https://github.com/prometheus/node_exporter/releases/download/v${version}/node_exporter-${version}.linux-amd64.tar.gz",
    extract      => true,
    extract_path => '/opt',
    creates      => "/opt/node_exporter-${version}.linux-amd64",
    cleanup      => true,
  }
  
  # 创建符号链接
  file { '/usr/local/bin/node_exporter':
    ensure  => 'link',
    target  => "/opt/node_exporter-${version}.linux-amd64/node_exporter",
    require => Archive["/tmp/node_exporter-${version}.linux-amd64.tar.gz"],
  }
  
  # Systemd服务文件
  file { '/etc/systemd/system/node_exporter.service':
    ensure  => 'file',
    owner   => 'root',
    group   => 'root',
    mode    => '0644',
    content => template('base/node_exporter.service.erb'),
    notify  => [
      Exec['daemon-reload'],
      Service['node_exporter']
    ],
  }
  
  exec { 'daemon-reload':
    command     => '/bin/systemctl daemon-reload',
    refreshonly => true,
  }
  
  service { 'node_exporter':
    ensure  => 'running',
    enable  => true,
    require => [
      File['/usr/local/bin/node_exporter'],
      File['/etc/systemd/system/node_exporter.service'],
      User['node_exporter']
    ],
  }
}
```

### Web服务器模块

```puppet
# modules/webserver/manifests/init.pp
# Web服务器模块

class webserver {
  # 包含子模块
  include ::webserver::nginx
  include ::webserver::php
  include ::webserver::ssl
  include ::webserver::monitoring
  
  # 确保基础模块先执行
  Class['::base'] -> Class['::webserver']
}

# modules/webserver/manifests/nginx.pp
class webserver::nginx {
  # 从Hiera获取配置
  $nginx_version = lookup('nginx::version', String, 'first', 'latest')
  $worker_processes = lookup('nginx::worker_processes', String, 'first', 'auto')
  $worker_connections = lookup('nginx::worker_connections', Integer, 'first', 1024)
  $client_max_body_size = lookup('nginx::client_max_body_size', String, 'first', '100M')
  
  # 安装Nginx
  case $::osfamily {
    'RedHat': {
      # 添加Nginx官方仓库
      yumrepo { 'nginx':
        ensure   => 'present',
        name     => 'nginx',
        descr    => 'nginx repo',
        baseurl  => 'http://nginx.org/packages/centos/$releasever/$basearch/',
        enabled  => 1,
        gpgcheck => 1,
        gpgkey   => 'https://nginx.org/keys/nginx_signing.key',
      }
      
      package { 'nginx':
        ensure  => $nginx_version,
        require => Yumrepo['nginx'],
      }
    }
    'Debian': {
      # 添加Nginx官方仓库
      apt::source { 'nginx':
        location => 'http://nginx.org/packages/ubuntu/',
        release  => $::lsbdistcodename,
        repos    => 'nginx',
        key      => {
          'id'     => '573BFD6B3D8FBC641079A6ABABF5BD827BD9BF62',
          'source' => 'https://nginx.org/keys/nginx_signing.key',
        },
      }
      
      package { 'nginx':
        ensure  => $nginx_version,
        require => Apt::Source['nginx'],
      }
    }
    default: {
      package { 'nginx':
        ensure => $nginx_version,
      }
    }
  }
  
  # Nginx主配置文件
  file { '/etc/nginx/nginx.conf':
    ensure  => 'file',
    owner   => 'root',
    group   => 'root',
    mode    => '0644',
    content => template('webserver/nginx.conf.erb'),
    notify  => Service['nginx'],
    require => Package['nginx'],
  }
  
  # 配置目录
  file { ['/etc/nginx/conf.d', '/etc/nginx/sites-available', '/etc/nginx/sites-enabled']:
    ensure  => 'directory',
    owner   => 'root',
    group   => 'root',
    mode    => '0755',
    require => Package['nginx'],
  }
  
  # 删除默认站点
  file { '/etc/nginx/conf.d/default.conf':
    ensure  => 'absent',
    notify  => Service['nginx'],
    require => Package['nginx'],
  }
  
  # 创建网站根目录
  file { '/var/www':
    ensure => 'directory',
    owner  => 'nginx',
    group  => 'nginx',
    mode   => '0755',
  }
  
  # 日志目录
  file { '/var/log/nginx':
    ensure  => 'directory',
    owner   => 'nginx',
    group   => 'nginx',
    mode    => '0755',
    require => Package['nginx'],
  }
  
  # 启动服务
  service { 'nginx':
    ensure  => 'running',
    enable  => true,
    require => Package['nginx'],
  }
  
  # 防火墙配置
  if $::osfamily == 'RedHat' {
    firewalld_rich_rule { 'Accept HTTP':
      ensure => present,
      zone   => 'public',
      source => '0.0.0.0/0',
      service => 'http',
      action  => 'accept',
      notify  => Service['firewalld'],
    }
    
    firewalld_rich_rule { 'Accept HTTPS':
      ensure => present,
      zone   => 'public',
      source => '0.0.0.0/0',
      service => 'https',
      action  => 'accept',
      notify  => Service['firewalld'],
    }
  }
  
  # 创建虚拟主机
  $vhosts = lookup('nginx::vhosts', Hash, 'deep', {})
  
  $vhosts.each |String $site_name, Hash $site_config| {
    webserver::nginx::vhost { $site_name:
      * => $site_config,
    }
  }
}

# 虚拟主机定义类型
define webserver::nginx::vhost (
  String $server_name = $title,
  String $document_root = "/var/www/${title}",
  Optional[String] $listen_port = '80',
  Optional[String] $ssl_port = '443',
  Boolean $ssl_enabled = false,
  Boolean $php_enabled = false,
  Optional[String] $ssl_cert = undef,
  Optional[String] $ssl_key = undef,
  Hash $extra_config = {},
) {
  
  # 创建网站目录
  file { $document_root:
    ensure => 'directory',
    owner  => 'nginx',
    group  => 'nginx',
    mode   => '0755',
  }
  
  # 默认首页
  file { "${document_root}/index.html":
    ensure  => 'file',
    owner   => 'nginx',
    group   => 'nginx',
    mode    => '0644',
    content => template('webserver/default_index.html.erb'),
    require => File[$document_root],
  }
  
  # 虚拟主机配置文件
  file { "/etc/nginx/sites-available/${title}":
    ensure  => 'file',
    owner   => 'root',
    group   => 'root',
    mode    => '0644',
    content => template('webserver/vhost.conf.erb'),
    notify  => Service['nginx'],
  }
  
  # 启用站点
  file { "/etc/nginx/sites-enabled/${title}":
    ensure  => 'link',
    target  => "/etc/nginx/sites-available/${title}",
    require => File["/etc/nginx/sites-available/${title}"],
    notify  => Service['nginx'],
  }
  
  # 日志目录
  file { "/var/log/nginx/${title}":
    ensure => 'directory',
    owner  => 'nginx',
    group  => 'nginx',
    mode   => '0755',
  }
}

# modules/webserver/manifests/php.pp
class webserver::php {
  # 从Hiera获取PHP配置
  $php_enabled = lookup('php::enabled', Boolean, 'first', false)
  
  if $php_enabled {
    $php_version = lookup('php::version', String, 'first', '7.4')
    $php_modules = lookup('php::modules', Array[String], 'deep', [
      'fpm', 'mysql', 'curl', 'gd', 'mbstring', 'xml', 'zip', 'opcache'
    ])
    
    # 构建包名列表
    case $::osfamily {
      'RedHat': {
        # 添加Remi仓库
        package { 'epel-release':
          ensure => 'installed',
        }
        
        yumrepo { 'remi':
          ensure   => 'present',
          name     => 'remi',
          descr    => 'Remi Repository',
          baseurl  => 'http://rpms.remirepo.net/enterprise/$releasever/remi/$basearch/',
          enabled  => 1,
          gpgcheck => 1,
          gpgkey   => 'http://rpms.remirepo.net/RPM-GPG-KEY-remi',
          require  => Package['epel-release'],
        }
        
        $php_packages = $php_modules.map |$module| {
          "php${regsubst($php_version, '\.', '')}-php-${module}"
        }
      }
      'Debian': {
        # 添加Ondrej PPA
        apt::ppa { 'ppa:ondrej/php': }
        
        $php_packages = $php_modules.map |$module| {
          "php${php_version}-${module}"
        }
      }
      default: {
        fail("不支持的操作系统: ${::osfamily}")
      }
    }
    
    # 安装PHP包
    package { $php_packages:
      ensure => 'installed',
    }
    
    # PHP-FPM配置
    $fpm_service = $::osfamily ? {
      'RedHat' => "php${regsubst($php_version, '\.', '')}-php-fpm",
      'Debian' => "php${php_version}-fpm",
      default  => 'php-fpm',
    }
    
    service { $fpm_service:
      ensure  => 'running',
      enable  => true,
      require => Package[$php_packages],
    }
    
    # PHP-FPM池配置
    $fpm_config_dir = $::osfamily ? {
      'RedHat' => "/etc/opt/remi/php${regsubst($php_version, '\.', '')}/php-fpm.d",
      'Debian' => "/etc/php/${php_version}/fpm/pool.d",
      default  => '/etc/php-fpm.d',
    }
    
    file { "${fpm_config_dir}/www.conf":
      ensure  => 'file',
      owner   => 'root',
      group   => 'root',
      mode    => '0644',
      content => template('webserver/php-fpm-pool.conf.erb'),
      notify  => Service[$fmp_service],
      require => Package[$php_packages],
    }
    
    # PHP配置优化
    $php_ini_dir = $::osfamily ? {
      'RedHat' => "/etc/opt/remi/php${regsubst($php_version, '\.', '')}/",
      'Debian' => "/etc/php/${php_version}/fpm/",
      default  => '/etc/php/',
    }
    
    file { "${php_ini_dir}/conf.d/99-puppet.ini":
      ensure  => 'file',
      owner   => 'root',
      group   => 'root',
      mode    => '0644',
      content => template('webserver/php-custom.ini.erb'),
      notify  => Service[$fpm_service],
      require => Package[$php_packages],
    }
  }
}

# modules/webserver/manifests/ssl.pp
class webserver::ssl {
  $ssl_enabled = lookup('ssl::enabled', Boolean, 'first', false)
  
  if $ssl_enabled {
    # SSL目录
    file { '/etc/ssl/private':
      ensure => 'directory',
      owner  => 'root',
      group  => 'root',
      mode   => '0700',
    }
    
    # Let's Encrypt配置
    $letsencrypt_enabled = lookup('ssl::letsencrypt::enabled', Boolean, 'first', false)
    
    if $letsencrypt_enabled {
      include ::webserver::ssl::letsencrypt
    }
    
    # 自签名证书（开发环境）
    $selfsigned_enabled = lookup('ssl::selfsigned::enabled', Boolean, 'first', false)
    
    if $selfsigned_enabled {
      include ::webserver::ssl::selfsigned
    }
  }
}

class webserver::ssl::letsencrypt {
  # 安装Certbot
  package { 'certbot':
    ensure => 'installed',
  }
  
  # 获取证书的域名列表
  $domains = lookup('ssl::letsencrypt::domains', Array[String], 'deep', [])
  $email = lookup('ssl::letsencrypt::email', String, 'first', 'admin@example.com')
  
  $domains.each |String $domain| {
    exec { "letsencrypt-${domain}":
      command => "/usr/bin/certbot certonly --webroot -w /var/www/html -d ${domain} --email ${email} --agree-tos --non-interactive",
      creates => "/etc/letsencrypt/live/${domain}/fullchain.pem",
      require => Package['certbot'],
    }
  }
  
  # 证书续期定时任务
  cron { 'letsencrypt-renewal':
    command => '/usr/bin/certbot renew --quiet',
    user    => 'root',
    hour    => '2',
    minute  => '30',
    require => Package['certbot'],
  }
}

class webserver::ssl::selfsigned {
  $domains = lookup('ssl::selfsigned::domains', Array[String], 'deep', ['localhost'])
  
  $domains.each |String $domain| {
    exec { "selfsigned-${domain}":
      command => "/usr/bin/openssl req -x509 -nodes -days 365 -newkey rsa:2048 -keyout /etc/ssl/private/${domain}.key -out /etc/ssl/certs/${domain}.crt -subj '/C=CN/ST=Beijing/L=Beijing/O=Company/CN=${domain}'",
      creates => "/etc/ssl/certs/${domain}.crt",
      require => File['/etc/ssl/private'],
    }
  }
}
```

### 高级配置管理

```puppet
# modules/webserver/manifests/monitoring.pp
class webserver::monitoring {
  $monitoring_enabled = lookup('monitoring::nginx::enabled', Boolean, 'first', false)
  
  if $monitoring_enabled {
    # Nginx状态页面
    file { '/etc/nginx/conf.d/status.conf':
      ensure  => 'file',
      owner   => 'root',
      group   => 'root',
      mode    => '0644',
      content => template('webserver/nginx-status.conf.erb'),
      notify  => Service['nginx'],
    }
    
    # Nginx Exporter
    $exporter_version = lookup('monitoring::nginx_exporter::version', String, 'first', '0.10.0')
    $exporter_port = lookup('monitoring::nginx_exporter::port', Integer, 'first', 9113)
    
    user { 'nginx_exporter':
      ensure => 'present',
      system => true,
      shell  => '/bin/false',
      home   => '/var/lib/nginx_exporter',
    }
    
    archive { "/tmp/nginx-prometheus-exporter_${exporter_version}_linux_amd64.tar.gz":
      ensure       => 'present',
      source       => "https://github.com/nginxinc/nginx-prometheus-exporter/releases/download/v${exporter_version}/nginx-prometheus-exporter_${exporter_version}_linux_amd64.tar.gz",
      extract      => true,
      extract_path => '/opt',
      creates      => "/opt/nginx-prometheus-exporter",
      cleanup      => true,
    }
    
    file { '/usr/local/bin/nginx_exporter':
      ensure  => 'link',
      target  => '/opt/nginx-prometheus-exporter',
      require => Archive["/tmp/nginx-prometheus-exporter_${exporter_version}_linux_amd64.tar.gz"],
    }
    
    file { '/etc/systemd/system/nginx_exporter.service':
      ensure  => 'file',
      owner   => 'root',
      group   => 'root',
      mode    => '0644',
      content => template('webserver/nginx_exporter.service.erb'),
      notify  => [
        Exec['nginx-exporter-daemon-reload'],
        Service['nginx_exporter']
      ],
    }
    
    exec { 'nginx-exporter-daemon-reload':
      command     => '/bin/systemctl daemon-reload',
      refreshonly => true,
    }
    
    service { 'nginx_exporter':
      ensure  => 'running',
      enable  => true,
      require => [
        File['/usr/local/bin/nginx_exporter'],
        File['/etc/systemd/system/nginx_exporter.service'],
        User['nginx_exporter']
      ],
    }
  }
}
```

## Hiera数据层级

### 数据层级配置

```yaml
# /etc/puppetlabs/puppet/hiera.yaml
---
version: 5
defaults:
  datadir: data
  data_hash: yaml_data

hierarchy:
  # 节点特定配置
  - name: "Per-node data"
    path: "nodes/%{::trusted.certname}.yaml"
  
  # 环境和角色组合
  - name: "Per-environment-role data"
    path: "environments/%{::environment}/roles/%{::role}.yaml"
  
  # 角色特定配置
  - name: "Per-role data"
    path: "roles/%{::role}.yaml"
  
  # 环境特定配置
  - name: "Per-environment data"
    path: "environments/%{::environment}.yaml"
  
  # 操作系统特定配置
  - name: "Per-OS data"
    path: "os/%{::osfamily}.yaml"
  
  # 数据中心特定配置
  - name: "Per-datacenter data"
    path: "datacenter/%{::datacenter}.yaml"
  
  # 通用配置
  - name: "Common data"
    path: "common.yaml"
```

### 环境配置数据

```yaml
# /etc/puppetlabs/code/environments/production/data/common.yaml
---
# 通用配置
base::timezone: 'Asia/Shanghai'
base::users::ops::ssh_keys:
  - 'ssh-rsa AAAAB3NzaC1yc2EAAAADAQABAAABgQC7... ops@company.com'
  - 'ssh-rsa AAAAB3NzaC1yc2EAAAADAQABAAABgQC8... admin@company.com'

base::users::absent:
  - 'testuser'
  - 'olduser'

# NTP配置
ntp::servers:
  - '0.pool.ntp.org'
  - '1.pool.ntp.org'
  - '2.pool.ntp.org'

# SSH配置
ssh::port: 22
ssh::permit_root_login: false
ssh::password_authentication: false
ssh::max_auth_tries: 3

# 监控配置
monitoring::enabled: true
monitoring::prometheus_server: 'prometheus.company.com:9090'

monitoring::node_exporter::version: '1.3.1'
monitoring::node_exporter::port: 9100

---
# /etc/puppetlabs/code/environments/production/data/roles/webserver.yaml
---
# Web服务器角色配置
role: 'webserver'

# Nginx配置
nginx::version: 'latest'
nginx::worker_processes: 'auto'
nginx::worker_connections: 2048
nginx::client_max_body_size: '100M'

nginx::vhosts:
  'www.company.com':
    server_name: 'www.company.com company.com'
    document_root: '/var/www/company.com'
    ssl_enabled: true
    php_enabled: true
  
  'api.company.com':
    server_name: 'api.company.com'
    document_root: '/var/www/api'
    ssl_enabled: true
    php_enabled: true

# PHP配置
php::enabled: true
php::version: '7.4'
php::modules:
  - 'fpm'
  - 'mysql'
  - 'redis'
  - 'curl'
  - 'gd'
  - 'mbstring'
  - 'xml'
  - 'zip'
  - 'opcache'
  - 'intl'

php::max_execution_time: 60
php::memory_limit: '256M'
php::post_max_size: '100M'
php::upload_max_filesize: '100M'
php::max_file_uploads: 20

php::fpm::pm_max_children: 50
php::fpm::pm_start_servers: 10
php::fpm::pm_min_spare_servers: 5
php::fpm::pm_max_spare_servers: 20

# SSL配置
ssl::enabled: true
ssl::letsencrypt::enabled: true
ssl::letsencrypt::email: 'admin@company.com'
ssl::letsencrypt::domains:
  - 'www.company.com'
  - 'company.com'
  - 'api.company.com'

# 监控配置
monitoring::nginx::enabled: true
monitoring::nginx_exporter::version: '0.10.0'
monitoring::nginx_exporter::port: 9113

---
# /etc/puppetlabs/code/environments/production/data/roles/database.yaml
---
# 数据库服务器角色配置
role: 'database'

# MySQL配置
mysql::enabled: true
mysql::version: '8.0'
mysql::root_password: '%{lookup("mysql::root_password")}'

mysql::bind_address: '0.0.0.0'
mysql::port: 3306

# 性能参数
mysql::max_connections: 500
mysql::innodb_buffer_pool_size: '2G'
mysql::innodb_log_file_size: '256M'
mysql::query_cache_size: '64M'
mysql::long_query_time: 2

# 数据库和用户
mysql::databases:
  webapp:
    charset: 'utf8mb4'
    collate: 'utf8mb4_unicode_ci'
    users:
      - name: 'webapp_user'
        password: '%{lookup("mysql::webapp_password")}'
        host: '%'
        privileges: 'ALL PRIVILEGES'
      - name: 'readonly_user'
        password: '%{lookup("mysql::readonly_password")}'
        host: '%'
        privileges: 'SELECT'

# 备份配置
mysql::backup::enabled: true
mysql::backup::schedule: '2 0 * * *'
mysql::backup::retention: 7

# 监控配置
monitoring::mysql::enabled: true
monitoring::mysql_exporter::version: '0.14.0'
monitoring::mysql_exporter::port: 9104

---
# /etc/puppetlabs/code/environments/production/data/environments/production.yaml
---
# 生产环境配置
environment: 'production'

# 安全加固
security::ssh::disable_root: true
security::firewall::enabled: true
security::fail2ban::enabled: true

# 性能优化
performance::kernel::optimization: true
performance::network::optimization: true

# 日志级别
logging::level: 'warn'
logging::retention: 30

# 备份配置
backup::enabled: true
backup::schedule: '0 2 * * *'
backup::retention: 30

---
# /etc/puppetlabs/code/environments/staging/data/environments/staging.yaml
---
# 测试环境配置
environment: 'staging'

# 安全配置（相对宽松）
security::ssh::disable_root: false
security::firewall::enabled: false
security::fail2ban::enabled: false

# 日志级别
logging::level: 'info'
logging::retention: 7

# 备份配置
backup::enabled: false
```

---

> 这Puppet就像相声界的老规矩一样，一板一眼，规规矩矩。企业级的配置管理就要这样严谨，每个节点都按照标准来，绝不能马虎。掌握了Puppet，您就是企业级运维的总导演了！

## 总结

1. **企业架构**：高可用集群，稳如泰山
2. **模块开发**：标准化组件，复用性强
3. **数据管理**：Hiera分层，配置灵活
4. **安全规范**：企业级标准，安全可靠
5. **监控集成**：全方位监控，运维无忧

掌握了Puppet企业级配置管理，您就能把成千上万台服务器管理得像军队一样整齐划一！
