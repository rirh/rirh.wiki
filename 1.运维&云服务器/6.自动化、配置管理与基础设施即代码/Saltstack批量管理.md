# Saltstack批量管理

> 话说这Saltstack啊，就像相声里的群口相声，一个指挥，千万个演员同时表演。今天咱就聊聊怎么用Saltstack管理成千上万台服务器，让它们像训练有素的合唱团一样整齐划一。

## 基础架构搭建

### Master-Minion架构部署
Saltstack就是这么设计的，一个师父带一群徒弟：

```bash
#!/bin/bash
# Saltstack集群部署脚本 - 一键搞定整个班子

# 环境检查
check_environment() {
    echo "检查环境，就像验收演员基本功"
    
    # 检查系统版本
    if [ -f /etc/redhat-release ]; then
        OS="centos"
        VERSION=$(rpm -q --queryformat '%{VERSION}' centos-release)
    elif [ -f /etc/debian_version ]; then
        OS="ubuntu"
        VERSION=$(lsb_release -rs)
    else
        echo "不支持的操作系统，这戏没法演"
        exit 1
    fi
    
    echo "操作系统: $OS $VERSION"
    
    # 检查网络
    if ! ping -c 1 8.8.8.8 &> /dev/null; then
        echo "网络不通，这就像演员失声一样严重"
        exit 1
    fi
    
    echo "环境检查完成，可以开始搭台子了"
}

# 安装Salt Master
install_salt_master() {
    echo "安装Salt Master，就像培养主持人"
    
    local master_ip=${1:-$(hostname -I | awk '{print $1}')}
    
    case $OS in
        "centos")
            # 添加Salt仓库
            yum install -y https://repo.saltproject.io/py3/redhat/salt-py3-repo-latest.el${VERSION}.noarch.rpm
            yum clean expire-cache
            yum install -y salt-master salt-minion salt-ssh salt-syndic salt-cloud salt-api
            ;;
        "ubuntu")
            # 添加Salt仓库
            wget -O - https://repo.saltproject.io/py3/ubuntu/${VERSION}/amd64/latest/SALTSTACK-GPG-KEY.pub | apt-key add -
            echo "deb http://repo.saltproject.io/py3/ubuntu/${VERSION}/amd64/latest bionic main" > /etc/apt/sources.list.d/saltstack.list
            apt update
            apt install -y salt-master salt-minion salt-ssh salt-syndic salt-cloud salt-api
            ;;
    esac
    
    # 配置Salt Master
    cat > /etc/salt/master << EOF
# Salt Master配置 - 主持人的台词本

# 网络配置
interface: 0.0.0.0
publish_port: 4505
ret_port: 4506

# 工作目录
cachedir: /var/cache/salt/master
sock_dir: /var/run/salt/master

# 日志配置
log_file: /var/log/salt/master
log_level: warning
log_level_logfile: info

# 安全配置
auto_accept: False
autosign_timeout: 120
autosign_grains_dir: /etc/salt/autosign_grains

# 文件服务器
file_roots:
  base:
    - /srv/salt
  dev:
    - /srv/salt/dev
  staging:
    - /srv/salt/staging
  prod:
    - /srv/salt/prod

# Pillar配置
pillar_roots:
  base:
    - /srv/pillar
  dev:
    - /srv/pillar/dev
  staging:
    - /srv/pillar/staging
  prod:
    - /srv/pillar/prod

# 扩展模块
extension_modules: /srv/salt/_modules

# 外部认证
external_auth:
  pam:
    saltuser:
      - '.*'
      - '@wheel'
      - '@runner'

# API配置
rest_cherrypy:
  port: 8000
  host: 0.0.0.0
  debug: False
  ssl_crt: /etc/ssl/certs/localhost.crt
  ssl_key: /etc/ssl/private/localhost.key

# 集群配置
order_masters: True
syndic_master: ${master_ip}

# 事件总线
event_publisher_pub_hwm: 20000
event_publisher_push_hwm: 20000

# 性能优化
worker_threads: 5
timeout: 5
gather_job_timeout: 10
max_open_files: 65536

# 自定义配置
custom_modules: /srv/salt/_modules
custom_grains: /srv/salt/_grains
custom_states: /srv/salt/_states
EOF

    # 创建目录结构
    mkdir -p /srv/{salt,pillar}/{base,dev,staging,prod}
    mkdir -p /srv/salt/{_modules,_grains,_states,_runners,_returners}
    mkdir -p /var/log/salt
    
    # 启动服务
    systemctl enable salt-master
    systemctl start salt-master
    
    echo "Salt Master安装完成，IP: $master_ip"
}

# 安装Salt Minion
install_salt_minion() {
    echo "安装Salt Minion，就像招募演员"
    
    local master_ip=$1
    local minion_id=${2:-$(hostname)}
    
    if [ -z "$master_ip" ]; then
        echo "请提供Master IP地址"
        exit 1
    fi
    
    case $OS in
        "centos")
            yum install -y https://repo.saltproject.io/py3/redhat/salt-py3-repo-latest.el${VERSION}.noarch.rpm
            yum clean expire-cache
            yum install -y salt-minion
            ;;
        "ubuntu")
            wget -O - https://repo.saltproject.io/py3/ubuntu/${VERSION}/amd64/latest/SALTSTACK-GPG-KEY.pub | apt-key add -
            echo "deb http://repo.saltproject.io/py3/ubuntu/${VERSION}/amd64/latest bionic main" > /etc/apt/sources.list.d/saltstack.list
            apt update
            apt install -y salt-minion
            ;;
    esac
    
    # 配置Salt Minion
    cat > /etc/salt/minion << EOF
# Salt Minion配置 - 演员的基本信息

# Master配置
master: ${master_ip}
master_port: 4506

# Minion标识
id: ${minion_id}

# 缓存目录
cachedir: /var/cache/salt/minion

# 日志配置
log_file: /var/log/salt/minion
log_level: warning
log_level_logfile: info

# 备用Master
master_type: str
master_alive_interval: 30
master_tries: 1
auth_timeout: 60
auth_safemode: False

# 模块配置
modules_max_memory: -1
grains_refresh_every: 1

# 自定义Grains
grains:
  roles:
    - webserver
  environment: ${ENVIRONMENT:-production}
  datacenter: ${DATACENTER:-dc1}

# 启动时运行
startup_states: highstate
sls_list:
  - base

# 文件客户端配置
file_client: remote
file_roots:
  base:
    - /srv/salt

# Pillar配置
pillar_roots:
  base:
    - /srv/pillar

# 多进程配置
multiprocessing: True
process_count_max: 10

# 网络配置
tcp_keepalive: True
tcp_keepalive_idle: 300
tcp_keepalive_cnt: 3
tcp_keepalive_intvl: 30

# 安全配置
verify_master_pubkey_sign: False
always_verify_signature: False

# 备份配置
backup_mode: minion
EOF

    # 启动服务
    systemctl enable salt-minion
    systemctl start salt-minion
    
    echo "Salt Minion安装完成，ID: $minion_id"
    echo "请在Master上接受此Minion的密钥"
}

# 配置高可用Master
setup_ha_master() {
    echo "配置高可用Master集群"
    
    local master1_ip=$1
    local master2_ip=$2
    local vip=$3
    
    # 安装Keepalived
    case $OS in
        "centos")
            yum install -y keepalived
            ;;
        "ubuntu")
            apt install -y keepalived
            ;;
    esac
    
    # 配置Keepalived
    cat > /etc/keepalived/keepalived.conf << EOF
global_defs {
    router_id SALT_MASTER_HA
}

vrrp_script chk_salt {
    script "/usr/bin/killall -0 salt-master"
    interval 2
    weight 2
    fall 3
    rise 2
}

vrrp_instance VI_1 {
    state MASTER
    interface eth0
    virtual_router_id 51
    priority 100
    advert_int 1
    authentication {
        auth_type PASS
        auth_pass saltpass
    }
    virtual_ipaddress {
        ${vip}
    }
    track_script {
        chk_salt
    }
}
EOF

    systemctl enable keepalived
    systemctl start keepalived
    
    echo "高可用Master配置完成，VIP: $vip"
}

# 主函数
main() {
    echo "开始部署Saltstack集群，这出戏要开演了"
    
    check_environment
    
    case "$1" in
        "master")
            install_salt_master "$2"
            ;;
        "minion")
            install_salt_minion "$2" "$3"
            ;;
        "ha")
            setup_ha_master "$2" "$3" "$4"
            ;;
        *)
            echo "用法: $0 {master|minion|ha} [参数]"
            echo "master [ip]: 安装Salt Master"
            echo "minion <master_ip> [minion_id]: 安装Salt Minion"
            echo "ha <master1_ip> <master2_ip> <vip>: 配置高可用"
            ;;
    esac
}

main "$@"
```

## 状态文件编写

### 基础状态模块
Salt的状态文件就像相声的剧本，要写得清楚明白：

```yaml
# /srv/salt/base/init.sls - 基础状态
# 这是所有Minion都要执行的基础配置

{% set os_family = grains['os_family'] %}
{% set environment = pillar.get('environment', 'production') %}

# 基础软件包安装
base_packages:
  pkg.installed:
    - names:
      - vim
      - curl
      - wget
      - git
      - htop
      - tree
      - unzip
      {% if os_family == 'RedHat' %}
      - epel-release
      - yum-utils
      {% elif os_family == 'Debian' %}
      - apt-transport-https
      - ca-certificates
      - gnupg
      - lsb-release
      {% endif %}

# 系统用户创建
ops_user:
  user.present:
    - name: ops
    - shell: /bin/bash
    - home: /home/ops
    - groups:
      - wheel
      {% if os_family == 'Debian' %}
      - sudo
      {% endif %}

# SSH密钥配置
ops_ssh_dir:
  file.directory:
    - name: /home/ops/.ssh
    - user: ops
    - group: ops
    - mode: 700
    - require:
      - user: ops_user

ops_authorized_keys:
  file.managed:
    - name: /home/ops/.ssh/authorized_keys
    - user: ops
    - group: ops
    - mode: 600
    - contents: |
        ssh-rsa AAAAB3NzaC1yc2EAAAADAQABAAABgQC7... ops@company.com
    - require:
      - file: ops_ssh_dir

# 系统时间同步
{% if os_family == 'RedHat' %}
chrony:
  pkg.installed: []
  service.running:
    - enable: True
    - require:
      - pkg: chrony

chrony_config:
  file.managed:
    - name: /etc/chrony.conf
    - source: salt://files/chrony.conf
    - template: jinja
    - context:
        ntp_servers: {{ pillar.get('ntp_servers', ['0.pool.ntp.org', '1.pool.ntp.org']) }}
    - watch_in:
      - service: chrony
{% elif os_family == 'Debian' %}
ntp:
  pkg.installed: []
  service.running:
    - enable: True
    - require:
      - pkg: ntp

ntp_config:
  file.managed:
    - name: /etc/ntp.conf
    - source: salt://files/ntp.conf
    - template: jinja
    - context:
        ntp_servers: {{ pillar.get('ntp_servers', ['0.pool.ntp.org', '1.pool.ntp.org']) }}
    - watch_in:
      - service: ntp
{% endif %}

# 防火墙配置
{% if os_family == 'RedHat' %}
firewalld:
  pkg.installed: []
  service.running:
    - enable: True
    - require:
      - pkg: firewalld

# SSH端口开放
ssh_firewall:
  firewalld.present:
    - name: ssh
    - permanent: True
    - immediate: True
    - require:
      - service: firewalld
{% endif %}

# 系统优化配置
system_limits:
  file.managed:
    - name: /etc/security/limits.conf
    - source: salt://files/limits.conf
    - template: jinja
    - backup: minion

sysctl_config:
  file.managed:
    - name: /etc/sysctl.d/99-salt.conf
    - contents: |
        # 网络优化
        net.core.rmem_default = 262144
        net.core.rmem_max = 16777216
        net.core.wmem_default = 262144
        net.core.wmem_max = 16777216
        net.ipv4.tcp_rmem = 4096 65536 16777216
        net.ipv4.tcp_wmem = 4096 65536 16777216
        
        # 文件句柄优化
        fs.file-max = 1000000
        
        # 进程优化
        kernel.pid_max = 4194304
  cmd.run:
    - name: sysctl -p /etc/sysctl.d/99-salt.conf
    - onchanges:
      - file: sysctl_config

# 日志配置
rsyslog_config:
  file.managed:
    - name: /etc/rsyslog.d/50-salt.conf
    - contents: |
        # Salt日志配置
        :programname, isequal, "salt-master" /var/log/salt/master.log
        :programname, isequal, "salt-minion" /var/log/salt/minion.log
        & stop
  service.running:
    - name: rsyslog
    - watch:
      - file: rsyslog_config

# 监控代理安装
{% if pillar.get('monitoring', {}).get('enabled', False) %}
node_exporter_user:
  user.present:
    - name: node_exporter
    - system: True
    - shell: /bin/false
    - home: /var/lib/node_exporter
    - createhome: False

node_exporter_install:
  archive.extracted:
    - name: /opt/node_exporter
    - source: https://github.com/prometheus/node_exporter/releases/download/v1.3.1/node_exporter-1.3.1.linux-amd64.tar.gz
    - source_hash: sha256=b2503fd932f85f4e5baf161268854bf5d22001869b84f00fd2d1f57b51b72424
    - archive_format: tar
    - if_missing: /opt/node_exporter/node_exporter-1.3.1.linux-amd64/node_exporter

node_exporter_link:
  file.symlink:
    - name: /usr/local/bin/node_exporter
    - target: /opt/node_exporter/node_exporter-1.3.1.linux-amd64/node_exporter
    - require:
      - archive: node_exporter_install

node_exporter_service:
  file.managed:
    - name: /etc/systemd/system/node_exporter.service
    - contents: |
        [Unit]
        Description=Node Exporter
        After=network.target
        
        [Service]
        Type=simple
        User=node_exporter
        ExecStart=/usr/local/bin/node_exporter
        Restart=always
        
        [Install]
        WantedBy=multi-user.target
  service.running:
    - name: node_exporter
    - enable: True
    - require:
      - file: node_exporter_service
      - file: node_exporter_link
      - user: node_exporter
{% endif %}
```

### Web服务器状态

```yaml
# /srv/salt/webserver/init.sls - Web服务器配置
# 专门给Web服务器用的状态

{% set nginx_version = pillar.get('nginx:version', 'latest') %}
{% set php_version = pillar.get('php:version', '7.4') %}

include:
  - base

# Nginx安装配置
nginx:
  pkg.installed:
    - version: {{ nginx_version if nginx_version != 'latest' else '' }}
  service.running:
    - enable: True
    - require:
      - pkg: nginx
    - watch:
      - file: nginx_config

nginx_config:
  file.managed:
    - name: /etc/nginx/nginx.conf
    - source: salt://files/nginx/nginx.conf
    - template: jinja
    - context:
        worker_processes: {{ grains['num_cpus'] }}
        worker_connections: {{ pillar.get('nginx:worker_connections', 1024) }}
    - backup: minion
    - require:
      - pkg: nginx

# 虚拟主机配置
{% for site, config in pillar.get('nginx:sites', {}).items() %}
nginx_site_{{ site }}:
  file.managed:
    - name: /etc/nginx/sites-available/{{ site }}
    - source: salt://files/nginx/site.conf
    - template: jinja
    - context:
        site_name: {{ site }}
        document_root: {{ config.get('document_root', '/var/www/' + site) }}
        server_name: {{ config.get('server_name', site) }}
        php_enabled: {{ config.get('php_enabled', False) }}
    - require:
      - pkg: nginx

nginx_site_enabled_{{ site }}:
  file.symlink:
    - name: /etc/nginx/sites-enabled/{{ site }}
    - target: /etc/nginx/sites-available/{{ site }}
    - require:
      - file: nginx_site_{{ site }}
    - watch_in:
      - service: nginx

# 网站目录
{{ site }}_directory:
  file.directory:
    - name: {{ config.get('document_root', '/var/www/' + site) }}
    - user: www-data
    - group: www-data
    - mode: 755
    - makedirs: True

# 默认页面
{{ site }}_index:
  file.managed:
    - name: {{ config.get('document_root', '/var/www/' + site) }}/index.html
    - contents: |
        <!DOCTYPE html>
        <html>
        <head>
            <title>{{ site }}</title>
        </head>
        <body>
            <h1>欢迎来到 {{ site }}！</h1>
            <p>这个页面由Salt自动生成，就像相声演员一样准时上台。</p>
        </body>
        </html>
    - user: www-data
    - group: www-data
    - mode: 644
    - require:
      - file: {{ site }}_directory
{% endfor %}

# PHP安装（如果需要）
{% if pillar.get('php:enabled', False) %}
{% set php_packages = [
    'php' + php_version + '-fpm',
    'php' + php_version + '-mysql',
    'php' + php_version + '-curl',
    'php' + php_version + '-gd',
    'php' + php_version + '-mbstring',
    'php' + php_version + '-xml',
    'php' + php_version + '-zip'
] %}

php_packages:
  pkg.installed:
    - names: {{ php_packages }}

php_fpm:
  service.running:
    - name: php{{ php_version }}-fpm
    - enable: True
    - require:
      - pkg: php_packages
    - watch:
      - file: php_fpm_config

php_fpm_config:
  file.managed:
    - name: /etc/php/{{ php_version }}/fpm/pool.d/www.conf
    - source: salt://files/php/www.conf
    - template: jinja
    - context:
        php_version: {{ php_version }}
        pm_max_children: {{ pillar.get('php:pm_max_children', 50) }}
    - backup: minion
    - require:
      - pkg: php_packages
{% endif %}

# SSL证书配置
{% if pillar.get('ssl:enabled', False) %}
ssl_directory:
  file.directory:
    - name: /etc/ssl/private
    - mode: 700

# Let's Encrypt证书
{% if pillar.get('ssl:letsencrypt', False) %}
certbot:
  pkg.installed: []

{% for domain in pillar.get('ssl:domains', []) %}
letsencrypt_{{ domain }}:
  cmd.run:
    - name: certbot certonly --nginx -d {{ domain }} --non-interactive --agree-tos --email {{ pillar.get('ssl:email') }}
    - unless: test -f /etc/letsencrypt/live/{{ domain }}/fullchain.pem
    - require:
      - pkg: certbot
      - service: nginx
{% endfor %}

# 证书自动续期
certbot_cron:
  cron.present:
    - name: certbot renew --quiet
    - user: root
    - minute: 0
    - hour: 2
    - daymonth: 1
    - require:
      - pkg: certbot
{% endif %}
{% endif %}

# 日志轮转
nginx_logrotate:
  file.managed:
    - name: /etc/logrotate.d/nginx
    - contents: |
        /var/log/nginx/*.log {
            daily
            missingok
            rotate 52
            compress
            delaycompress
            notifempty
            create 644 www-data adm
            sharedscripts
            prerotate
                if [ -d /etc/logrotate.d/httpd-prerotate ]; then \
                    run-parts /etc/logrotate.d/httpd-prerotate; \
                fi \
            endscript
            postrotate
                invoke-rc.d nginx rotate >/dev/null 2>&1
            endscript
        }

# 性能监控
{% if pillar.get('monitoring:nginx_enabled', False) %}
nginx_exporter:
  archive.extracted:
    - name: /opt/nginx_exporter
    - source: https://github.com/nginxinc/nginx-prometheus-exporter/releases/download/v0.10.0/nginx-prometheus-exporter_0.10.0_linux_amd64.tar.gz
    - source_hash: sha256=7b0b0e3b8b0d0a0b0a7e7c7e7d7f7c7e7d7f7c7e7d7f7c7e7d7f7c7e7d7f7c7e
    - archive_format: tar

nginx_exporter_service:
  file.managed:
    - name: /etc/systemd/system/nginx_exporter.service
    - contents: |
        [Unit]
        Description=Nginx Prometheus Exporter
        After=network.target
        
        [Service]
        Type=simple
        ExecStart=/opt/nginx_exporter/nginx-prometheus-exporter -nginx.scrape-uri=http://localhost/nginx_status
        Restart=always
        
        [Install]
        WantedBy=multi-user.target
  service.running:
    - name: nginx_exporter
    - enable: True
    - require:
      - file: nginx_exporter_service
      - archive: nginx_exporter

# Nginx状态页面
nginx_status:
  file.managed:
    - name: /etc/nginx/sites-available/status
    - contents: |
        server {
            listen 80;
            server_name localhost;
            
            location /nginx_status {
                stub_status on;
                access_log off;
                allow 127.0.0.1;
                deny all;
            }
        }
  file.symlink:
    - name: /etc/nginx/sites-enabled/status
    - target: /etc/nginx/sites-available/status
    - watch_in:
      - service: nginx
{% endif %}
```

### 数据库状态

```yaml
# /srv/salt/database/mysql.sls - MySQL数据库配置

{% set mysql_version = pillar.get('mysql:version', '8.0') %}
{% set mysql_root_password = pillar.get('mysql:root_password') %}

include:
  - base

# MySQL安装
mysql_server:
  pkg.installed:
    - name: mysql-server-{{ mysql_version }}

mysql_client:
  pkg.installed:
    - name: mysql-client-{{ mysql_version }}

mysql_service:
  service.running:
    - name: mysql
    - enable: True
    - require:
      - pkg: mysql_server
    - watch:
      - file: mysql_config

# MySQL配置
mysql_config:
  file.managed:
    - name: /etc/mysql/mysql.conf.d/saltstack.cnf
    - contents: |
        [mysqld]
        # 基础配置
        bind-address = {{ pillar.get('mysql:bind_address', '127.0.0.1') }}
        port = {{ pillar.get('mysql:port', 3306) }}
        
        # 性能优化
        max_connections = {{ pillar.get('mysql:max_connections', 200) }}
        innodb_buffer_pool_size = {{ pillar.get('mysql:innodb_buffer_pool_size', '128M') }}
        innodb_log_file_size = {{ pillar.get('mysql:innodb_log_file_size', '64M') }}
        query_cache_size = {{ pillar.get('mysql:query_cache_size', '16M') }}
        
        # 日志配置
        log-error = /var/log/mysql/error.log
        slow_query_log = 1
        slow_query_log_file = /var/log/mysql/slow.log
        long_query_time = {{ pillar.get('mysql:long_query_time', 2) }}
        
        # 字符集
        character-set-server = utf8mb4
        collation-server = utf8mb4_unicode_ci
    - require:
      - pkg: mysql_server

# 设置root密码
mysql_root_password:
  cmd.run:
    - name: mysql -e "ALTER USER 'root'@'localhost' IDENTIFIED WITH mysql_native_password BY '{{ mysql_root_password }}';"
    - unless: mysql -u root -p{{ mysql_root_password }} -e "SELECT 1"
    - require:
      - service: mysql_service

# 创建数据库和用户
{% for db_name, db_config in pillar.get('mysql:databases', {}).items() %}
mysql_database_{{ db_name }}:
  mysql_database.present:
    - name: {{ db_name }}
    - character_set: {{ db_config.get('charset', 'utf8mb4') }}
    - collate: {{ db_config.get('collate', 'utf8mb4_unicode_ci') }}
    - connection_user: root
    - connection_pass: {{ mysql_root_password }}
    - connection_charset: utf8mb4
    - require:
      - cmd: mysql_root_password

{% for user in db_config.get('users', []) %}
mysql_user_{{ user.name }}_{{ db_name }}:
  mysql_user.present:
    - name: {{ user.name }}
    - host: {{ user.get('host', 'localhost') }}
    - password: {{ user.password }}
    - connection_user: root
    - connection_pass: {{ mysql_root_password }}
    - connection_charset: utf8mb4
    - require:
      - mysql_database: mysql_database_{{ db_name }}

mysql_grants_{{ user.name }}_{{ db_name }}:
  mysql_grants.present:
    - grant: {{ user.get('privileges', 'ALL PRIVILEGES') }}
    - database: {{ db_name }}.*
    - user: {{ user.name }}
    - host: {{ user.get('host', 'localhost') }}
    - connection_user: root
    - connection_pass: {{ mysql_root_password }}
    - connection_charset: utf8mb4
    - require:
      - mysql_user: mysql_user_{{ user.name }}_{{ db_name }}
{% endfor %}
{% endfor %}

# 备份脚本
mysql_backup_script:
  file.managed:
    - name: /usr/local/bin/mysql_backup.sh
    - mode: 755
    - contents: |
        #!/bin/bash
        # MySQL备份脚本 - 就像给演出录像一样重要
        
        BACKUP_DIR="/var/backups/mysql"
        DATE=$(date +%Y%m%d_%H%M%S)
        MYSQL_USER="root"
        MYSQL_PASSWORD="{{ mysql_root_password }}"
        
        # 创建备份目录
        mkdir -p $BACKUP_DIR
        
        # 备份所有数据库
        mysqldump -u$MYSQL_USER -p$MYSQL_PASSWORD --all-databases \
            --single-transaction --routines --triggers > \
            $BACKUP_DIR/all_databases_$DATE.sql
        
        # 压缩备份文件
        gzip $BACKUP_DIR/all_databases_$DATE.sql
        
        # 删除7天前的备份
        find $BACKUP_DIR -name "*.sql.gz" -mtime +7 -delete
        
        echo "MySQL备份完成: all_databases_$DATE.sql.gz"

# 备份定时任务
mysql_backup_cron:
  cron.present:
    - name: /usr/local/bin/mysql_backup.sh
    - user: root
    - minute: 0
    - hour: 2
    - require:
      - file: mysql_backup_script

# 监控配置
{% if pillar.get('monitoring:mysql_enabled', False) %}
mysql_exporter_user:
  mysql_user.present:
    - name: exporter
    - host: localhost
    - password: {{ pillar.get('mysql:exporter_password', 'exporter_pass') }}
    - connection_user: root
    - connection_pass: {{ mysql_root_password }}

mysql_exporter_grants:
  mysql_grants.present:
    - grant: PROCESS,REPLICATION CLIENT,SELECT
    - database: '*.*'
    - user: exporter
    - host: localhost
    - connection_user: root
    - connection_pass: {{ mysql_root_password }}
    - require:
      - mysql_user: mysql_exporter_user

mysqld_exporter:
  archive.extracted:
    - name: /opt/mysqld_exporter
    - source: https://github.com/prometheus/mysqld_exporter/releases/download/v0.14.0/mysqld_exporter-0.14.0.linux-amd64.tar.gz
    - source_hash: sha256=fb6b6b0ff3e6a5b6b3f6e5f6e5f6e5f6e5f6e5f6e5f6e5f6e5f6e5f6e5f6e5f6
    - archive_format: tar

mysqld_exporter_config:
  file.managed:
    - name: /opt/mysqld_exporter/.my.cnf
    - mode: 600
    - contents: |
        [client]
        user=exporter
        password={{ pillar.get('mysql:exporter_password', 'exporter_pass') }}

mysqld_exporter_service:
  file.managed:
    - name: /etc/systemd/system/mysqld_exporter.service
    - contents: |
        [Unit]
        Description=MySQL Prometheus Exporter
        After=network.target
        
        [Service]
        Type=simple
        User=nobody
        ExecStart=/opt/mysqld_exporter/mysqld_exporter-0.14.0.linux-amd64/mysqld_exporter --config.my-cnf=/opt/mysqld_exporter/.my.cnf
        Restart=always
        
        [Install]
        WantedBy=multi-user.target
  service.running:
    - name: mysqld_exporter
    - enable: True
    - require:
      - file: mysqld_exporter_service
      - file: mysqld_exporter_config
      - archive: mysqld_exporter
{% endif %}
```

## 高级功能应用

### Pillar数据管理

```yaml
# /srv/pillar/top.sls - Pillar数据分发
base:
  '*':
    - common
    - users
    - monitoring
  
  'G@roles:webserver':
    - webserver
    - nginx
    - ssl
  
  'G@roles:database':
    - database
    - mysql
    - backup
  
  'G@roles:loadbalancer':
    - loadbalancer
    - haproxy
  
  'G@environment:production':
    - production
  
  'G@environment:staging':
    - staging
  
  'G@environment:development':
    - development

---
# /srv/pillar/common.sls - 通用配置
environment: production
datacenter: dc1

# NTP服务器
ntp_servers:
  - 0.pool.ntp.org
  - 1.pool.ntp.org
  - 2.pool.ntp.org

# DNS服务器
dns_servers:
  - 8.8.8.8
  - 8.8.4.4
  - 114.114.114.114

# 系统优化参数
system:
  max_open_files: 65536
  tcp_keepalive_time: 1200
  tcp_keepalive_intvl: 30
  tcp_keepalive_probes: 3

# 安全配置
security:
  ssh_port: 22
  allow_root_login: False
  password_authentication: False
  fail2ban_enabled: True

---
# /srv/pillar/webserver.sls - Web服务器配置
nginx:
  version: latest
  worker_connections: 1024
  
  sites:
    example.com:
      server_name: example.com www.example.com
      document_root: /var/www/example.com
      php_enabled: True
      ssl_enabled: True
    
    api.example.com:
      server_name: api.example.com
      document_root: /var/www/api
      php_enabled: True
      ssl_enabled: True

# PHP配置
php:
  enabled: True
  version: '7.4'
  pm_max_children: 50
  pm_start_servers: 10
  pm_min_spare_servers: 5
  pm_max_spare_servers: 20

# SSL配置
ssl:
  enabled: True
  letsencrypt: True
  email: admin@example.com
  domains:
    - example.com
    - www.example.com
    - api.example.com

---
# /srv/pillar/database.sls - 数据库配置
mysql:
  version: '8.0'
  root_password: 'SuperSecretRootPassword123!'
  bind_address: '0.0.0.0'
  port: 3306
  
  # 性能参数
  max_connections: 200
  innodb_buffer_pool_size: '512M'
  innodb_log_file_size: '128M'
  query_cache_size: '32M'
  long_query_time: 2
  
  # 数据库和用户
  databases:
    webapp:
      charset: utf8mb4
      collate: utf8mb4_unicode_ci
      users:
        - name: webapp_user
          password: 'WebAppPassword123!'
          host: '%'
          privileges: 'ALL PRIVILEGES'
        - name: readonly_user
          password: 'ReadOnlyPassword123!'
          host: '%'
          privileges: 'SELECT'
    
    analytics:
      charset: utf8mb4
      collate: utf8mb4_unicode_ci
      users:
        - name: analytics_user
          password: 'AnalyticsPassword123!'
          host: 'localhost'
          privileges: 'ALL PRIVILEGES'
  
  # 监控配置
  exporter_password: 'ExporterPassword123!'

---
# /srv/pillar/monitoring.sls - 监控配置
monitoring:
  enabled: True
  prometheus_server: prometheus.company.com:9090
  
  # 各种exporter配置
  node_exporter:
    enabled: True
    port: 9100
  
  nginx_exporter:
    enabled: True
    port: 9113
  
  mysql_exporter:
    enabled: True
    port: 9104
  
  # 告警配置
  alerting:
    webhook_url: https://hooks.slack.com/services/XXX/YYY/ZZZ
    email_recipients:
      - ops@company.com
      - admin@company.com

---
# /srv/pillar/users.sls - 用户管理
users:
  ops:
    fullname: Operations Team
    shell: /bin/bash
    groups:
      - wheel
      - docker
    ssh_keys:
      - ssh-rsa AAAAB3NzaC1yc2EAAAADAQABAAABgQC7... ops@company.com
  
  deploy:
    fullname: Deployment User
    shell: /bin/bash
    groups:
      - deploy
    ssh_keys:
      - ssh-rsa AAAAB3NzaC1yc2EAAAADAQABAAABgQC8... deploy@company.com
  
  monitoring:
    fullname: Monitoring User
    shell: /bin/false
    system: True
    groups:
      - monitoring

# 删除的用户列表
absent_users:
  - olduser
  - testuser
```

### 自定义模块开发

```python
# /srv/salt/_modules/custom_system.py
# 自定义系统模块

import os
import subprocess
import json
import logging

log = logging.getLogger(__name__)

def get_system_info():
    """
    获取系统详细信息
    就像给演员做体检一样全面
    """
    try:
        info = {}
        
        # CPU信息
        with open('/proc/cpuinfo', 'r') as f:
            cpuinfo = f.read()
            info['cpu_count'] = cpuinfo.count('processor')
            
        # 内存信息
        with open('/proc/meminfo', 'r') as f:
            meminfo = f.read()
            for line in meminfo.split('\n'):
                if 'MemTotal:' in line:
                    info['memory_total'] = int(line.split()[1]) * 1024
                elif 'MemAvailable:' in line:
                    info['memory_available'] = int(line.split()[1]) * 1024
        
        # 磁盘信息
        df_output = subprocess.check_output(['df', '-B1'], universal_newlines=True)
        disks = []
        for line in df_output.split('\n')[1:]:
            if line.strip():
                parts = line.split()
                if len(parts) >= 6:
                    disks.append({
                        'filesystem': parts[0],
                        'size': int(parts[1]),
                        'used': int(parts[2]),
                        'available': int(parts[3]),
                        'mountpoint': parts[5]
                    })
        info['disks'] = disks
        
        # 网络接口
        interfaces = {}
        for interface in os.listdir('/sys/class/net/'):
            if interface != 'lo':
                try:
                    with open(f'/sys/class/net/{interface}/address', 'r') as f:
                        mac = f.read().strip()
                    
                    # 获取IP地址
                    ip_output = subprocess.check_output(
                        ['ip', 'addr', 'show', interface], 
                        universal_newlines=True
                    )
                    ip = None
                    for line in ip_output.split('\n'):
                        if 'inet ' in line and not '127.0.0.1' in line:
                            ip = line.split()[1].split('/')[0]
                            break
                    
                    interfaces[interface] = {
                        'mac': mac,
                        'ip': ip
                    }
                except:
                    pass
        
        info['interfaces'] = interfaces
        
        # 系统负载
        with open('/proc/loadavg', 'r') as f:
            loadavg = f.read().strip().split()
            info['load_average'] = {
                '1min': float(loadavg[0]),
                '5min': float(loadavg[1]),
                '15min': float(loadavg[2])
            }
        
        # 运行时间
        with open('/proc/uptime', 'r') as f:
            uptime = float(f.read().split()[0])
            info['uptime'] = int(uptime)
        
        return info
        
    except Exception as e:
        log.error(f"获取系统信息失败: {e}")
        return {'error': str(e)}

def check_service_health(service_name):
    """
    检查服务健康状态
    """
    try:
        # 检查systemd服务状态
        result = subprocess.run(
            ['systemctl', 'is-active', service_name],
            capture_output=True,
            text=True
        )
        
        is_active = result.stdout.strip() == 'active'
        
        # 检查端口监听（如果是网络服务）
        listening_ports = []
        netstat_output = subprocess.check_output(
            ['netstat', '-tlnp'], 
            universal_newlines=True
        )
        
        for line in netstat_output.split('\n'):
            if service_name in line:
                parts = line.split()
                if len(parts) >= 4:
                    listening_ports.append(parts[3])
        
        return {
            'service': service_name,
            'active': is_active,
            'listening_ports': listening_ports,
            'status': 'healthy' if is_active else 'unhealthy'
        }
        
    except Exception as e:
        log.error(f"检查服务 {service_name} 失败: {e}")
        return {
            'service': service_name,
            'error': str(e),
            'status': 'error'
        }

def optimize_system():
    """
    系统优化操作
    """
    optimizations = []
    
    try:
        # 清理包缓存
        if os.path.exists('/usr/bin/apt'):
            subprocess.run(['apt', 'autoremove', '-y'], check=True)
            subprocess.run(['apt', 'autoclean'], check=True)
            optimizations.append('APT cache cleaned')
        elif os.path.exists('/usr/bin/yum'):
            subprocess.run(['yum', 'clean', 'all'], check=True)
            optimizations.append('YUM cache cleaned')
        
        # 清理临时文件
        temp_dirs = ['/tmp', '/var/tmp']
        for temp_dir in temp_dirs:
            if os.path.exists(temp_dir):
                subprocess.run(
                    ['find', temp_dir, '-type', 'f', '-atime', '+7', '-delete'],
                    check=True
                )
                optimizations.append(f'Cleaned old files in {temp_dir}')
        
        # 清理日志文件
        subprocess.run(['journalctl', '--vacuum-time=7d'], check=True)
        optimizations.append('Cleaned old journal logs')
        
        return {
            'status': 'success',
            'optimizations': optimizations
        }
        
    except Exception as e:
        log.error(f"系统优化失败: {e}")
        return {
            'status': 'error',
            'error': str(e),
            'optimizations': optimizations
        }

def backup_config_files(service_name):
    """
    备份配置文件
    """
    config_map = {
        'nginx': ['/etc/nginx/nginx.conf', '/etc/nginx/sites-available/'],
        'mysql': ['/etc/mysql/mysql.conf.d/', '/etc/mysql/my.cnf'],
        'apache2': ['/etc/apache2/apache2.conf', '/etc/apache2/sites-available/'],
        'ssh': ['/etc/ssh/sshd_config'],
        'cron': ['/etc/crontab', '/etc/cron.d/']
    }
    
    if service_name not in config_map:
        return {'error': f'不支持的服务: {service_name}'}
    
    try:
        import tarfile
        from datetime import datetime
        
        backup_dir = '/var/backups/salt'
        os.makedirs(backup_dir, exist_ok=True)
        
        timestamp = datetime.now().strftime('%Y%m%d_%H%M%S')
        backup_file = f'{backup_dir}/{service_name}_config_{timestamp}.tar.gz'
        
        with tarfile.open(backup_file, 'w:gz') as tar:
            for config_path in config_map[service_name]:
                if os.path.exists(config_path):
                    tar.add(config_path, arcname=os.path.basename(config_path))
        
        return {
            'status': 'success',
            'backup_file': backup_file,
            'service': service_name
        }
        
    except Exception as e:
        log.error(f"备份 {service_name} 配置失败: {e}")
        return {
            'status': 'error',
            'error': str(e),
            'service': service_name
        }
```

### 高级执行模块

```python
# /srv/salt/_modules/deployment.py
# 部署相关的自定义模块

import os
import subprocess
import json
import shutil
import tempfile
from datetime import datetime

def deploy_application(app_name, version, source_url, deploy_path):
    """
    应用部署模块
    就像安排演员上台一样精确
    """
    try:
        deployment_info = {
            'app_name': app_name,
            'version': version,
            'start_time': datetime.now().isoformat(),
            'steps': []
        }
        
        # 步骤1: 下载应用包
        deployment_info['steps'].append('开始下载应用包')
        temp_dir = tempfile.mkdtemp()
        
        if source_url.endswith('.git'):
            # Git仓库
            subprocess.run([
                'git', 'clone', '--branch', version, 
                source_url, temp_dir
            ], check=True)
        else:
            # 下载压缩包
            subprocess.run([
                'wget', '-O', f'{temp_dir}/app.tar.gz', source_url
            ], check=True)
            
            subprocess.run([
                'tar', '-xzf', f'{temp_dir}/app.tar.gz', 
                '-C', temp_dir, '--strip-components=1'
            ], check=True)
        
        deployment_info['steps'].append('应用包下载完成')
        
        # 步骤2: 备份当前版本
        if os.path.exists(deploy_path):
            backup_path = f'{deploy_path}.backup.{int(datetime.now().timestamp())}'
            shutil.move(deploy_path, backup_path)
            deployment_info['backup_path'] = backup_path
            deployment_info['steps'].append(f'当前版本已备份到: {backup_path}')
        
        # 步骤3: 部署新版本
        shutil.move(temp_dir, deploy_path)
        deployment_info['steps'].append(f'新版本已部署到: {deploy_path}')
        
        # 步骤4: 安装依赖
        if os.path.exists(f'{deploy_path}/requirements.txt'):
            subprocess.run([
                'pip', 'install', '-r', f'{deploy_path}/requirements.txt'
            ], check=True)
            deployment_info['steps'].append('Python依赖安装完成')
        
        if os.path.exists(f'{deploy_path}/package.json'):
            subprocess.run([
                'npm', 'install'
            ], cwd=deploy_path, check=True)
            deployment_info['steps'].append('Node.js依赖安装完成')
        
        # 步骤5: 权限设置
        subprocess.run(['chown', '-R', 'www-data:www-data', deploy_path], check=True)
        subprocess.run(['chmod', '-R', '755', deploy_path], check=True)
        deployment_info['steps'].append('权限设置完成')
        
        deployment_info['status'] = 'success'
        deployment_info['end_time'] = datetime.now().isoformat()
        
        return deployment_info
        
    except Exception as e:
        # 回滚操作
        if 'backup_path' in deployment_info:
            try:
                if os.path.exists(deploy_path):
                    shutil.rmtree(deploy_path)
                shutil.move(deployment_info['backup_path'], deploy_path)
                deployment_info['steps'].append('部署失败，已回滚到原版本')
            except:
                pass
        
        deployment_info['status'] = 'failed'
        deployment_info['error'] = str(e)
        deployment_info['end_time'] = datetime.now().isoformat()
        
        return deployment_info

def health_check(app_name, health_url, timeout=30):
    """
    应用健康检查
    """
    try:
        import requests
        
        response = requests.get(health_url, timeout=timeout)
        
        return {
            'app_name': app_name,
            'url': health_url,
            'status_code': response.status_code,
            'response_time': response.elapsed.total_seconds(),
            'healthy': response.status_code == 200,
            'timestamp': datetime.now().isoformat()
        }
        
    except Exception as e:
        return {
            'app_name': app_name,
            'url': health_url,
            'error': str(e),
            'healthy': False,
            'timestamp': datetime.now().isoformat()
        }

def rolling_update(service_name, new_image, replicas=3):
    """
    滚动更新
    """
    try:
        update_info = {
            'service': service_name,
            'new_image': new_image,
            'replicas': replicas,
            'steps': [],
            'start_time': datetime.now().isoformat()
        }
        
        # 检查当前服务状态
        result = subprocess.run([
            'systemctl', 'is-active', service_name
        ], capture_output=True, text=True)
        
        if result.stdout.strip() != 'active':
            raise Exception(f'服务 {service_name} 当前不在运行状态')
        
        update_info['steps'].append(f'服务 {service_name} 状态正常')
        
        # 这里可以添加Docker或Kubernetes的滚动更新逻辑
        # 示例：重启服务
        subprocess.run(['systemctl', 'restart', service_name], check=True)
        update_info['steps'].append(f'服务 {service_name} 重启完成')
        
        # 健康检查
        import time
        time.sleep(5)
        
        result = subprocess.run([
            'systemctl', 'is-active', service_name
        ], capture_output=True, text=True)
        
        if result.stdout.strip() == 'active':
            update_info['status'] = 'success'
            update_info['steps'].append('滚动更新完成，服务健康')
        else:
            raise Exception('服务启动失败')
        
        update_info['end_time'] = datetime.now().isoformat()
        return update_info
        
    except Exception as e:
        update_info['status'] = 'failed'
        update_info['error'] = str(e)
        update_info['end_time'] = datetime.now().isoformat()
        return update_info
```

---

> 这Saltstack就像指挥千军万马一样，一个命令下去，所有的服务器都能整齐划一地执行。配置管理、应用部署、系统监控，样样不落。就像相声演员要会说学逗唱一样，Saltstack也是十八般武艺样样精通。

## 总结

1. **架构搭建**：Master-Minion模式，一呼百应
2. **状态管理**：YAML配置，清晰明了
3. **数据分发**：Pillar系统，精准投放
4. **模块开发**：Python扩展，功能无限
5. **高级应用**：企业级功能，生产可用

掌握了Saltstack，您就是大规模运维的指挥官了！
