# Ansible自动化配置管理

> 话说这Ansible啊，就像相声里的捧哏，看似简单，实则深不可测。今天咱就聊聊怎么用Ansible把运维工作变成相声一样轻松愉快。

## 基础概念与安装

### Ansible是什么？
Ansible就是个"无代理"的配置管理工具，不用在目标机器上装客户端，就像相声演员不用化妆就能上台一样自然。

```bash
#!/bin/bash
# Ansible安装脚本 - 一键搞定

# 检测操作系统
detect_os() {
    if [ -f /etc/redhat-release ]; then
        OS="centos"
    elif [ -f /etc/debian_version ]; then
        OS="ubuntu"
    else
        echo "兄弟，这系统我还真不认识，您这是哪个山头的？"
        exit 1
    fi
}

# CentOS安装
install_centos() {
    echo "CentOS系统，老实人用的系统"
    yum install -y epel-release
    yum install -y ansible python3-pip
    
    # 安装常用模块
    pip3 install boto3 kubernetes netaddr
}

# Ubuntu安装  
install_ubuntu() {
    echo "Ubuntu系统，追求新潮的选择"
    apt update
    apt install -y software-properties-common
    add-apt-repository --yes --update ppa:ansible/ansible
    apt install -y ansible python3-pip
    
    # 安装常用模块
    pip3 install boto3 kubernetes netaddr
}

# 配置Ansible
config_ansible() {
    echo "开始配置Ansible，就像调音一样重要"
    
    # 创建配置目录
    mkdir -p /etc/ansible/inventories/{production,staging,development}
    
    # 主配置文件
    cat > /etc/ansible/ansible.cfg << 'EOF'
[defaults]
# 主机清单文件
inventory = /etc/ansible/inventories/production/hosts
# 禁用SSH密钥检查，省得麻烦
host_key_checking = False
# 日志文件
log_path = /var/log/ansible.log
# 并发数，别太猛了
forks = 10
# 超时时间
timeout = 30
# 重试次数
retry_files_enabled = True
retry_files_save_path = /tmp

[inventory]
# 启用插件
enable_plugins = host_list, script, auto, yaml, ini, toml

[privilege_escalation]
# 默认提权
become = True
become_method = sudo
become_user = root
become_ask_pass = False

[ssh_connection]
# SSH优化
ssh_args = -C -o ControlMaster=auto -o ControlPersist=60s
pipelining = True
control_path = /tmp/ansible-ssh-%%h-%%p-%%r
EOF

    # 创建示例主机清单
    cat > /etc/ansible/inventories/production/hosts << 'EOF'
[webservers]
web01 ansible_host=192.168.1.10 ansible_user=root
web02 ansible_host=192.168.1.11 ansible_user=root
web03 ansible_host=192.168.1.12 ansible_user=root

[databases]
db01 ansible_host=192.168.1.20 ansible_user=root
db02 ansible_host=192.168.1.21 ansible_user=root

[loadbalancers]
lb01 ansible_host=192.168.1.30 ansible_user=root
lb02 ansible_host=192.168.1.31 ansible_user=root

[monitoring]
monitor01 ansible_host=192.168.1.40 ansible_user=root

# 组变量
[webservers:vars]
http_port=80
max_clients=200

[databases:vars]
mysql_port=3306
mysql_datadir=/var/lib/mysql

[all:vars]
ansible_ssh_common_args='-o StrictHostKeyChecking=no'
EOF

    echo "配置完成，现在Ansible就像调好音的琴一样"
}

# 主函数
main() {
    echo "开始安装Ansible，咱们这就开始表演"
    detect_os
    
    case $OS in
        "centos")
            install_centos
            ;;
        "ubuntu")
            install_ubuntu
            ;;
    esac
    
    config_ansible
    
    # 测试连接
    echo "测试一下连接，看看咱们的观众在不在"
    ansible all -m ping
    
    echo "安装完成！现在您就是Ansible界的郭德纲了"
}

main "$@"
```

## Playbook编写技巧

### 基础Playbook结构
就像相声要有包袱一样，Playbook要有层次：

```yaml
# lamp-stack.yml - LAMP环境部署
---
- name: 部署LAMP环境 - 就像搭台子一样
  hosts: webservers
  become: yes
  vars:
    mysql_root_password: "StrongPassword123!"
    
  tasks:
    - name: 更新包管理器 - 先整理一下台面
      package:
        name: "*"
        state: latest
      when: ansible_os_family == "RedHat"
        
    - name: 安装Apache - 搭建舞台
      package:
        name: 
          - httpd
          - httpd-tools
        state: present
      notify: restart apache
        
    - name: 安装MySQL - 准备道具
      package:
        name:
          - mariadb-server
          - mariadb
          - python3-PyMySQL
        state: present
      notify: restart mysql
        
    - name: 安装PHP - 调试音响
      package:
        name:
          - php
          - php-mysql
          - php-fpm
          - php-opcache
        state: present
        
    - name: 启动并启用服务 - 开始表演
      systemd:
        name: "{{ item }}"
        state: started
        enabled: yes
      loop:
        - httpd
        - mariadb
        - php-fpm
        
    - name: 配置MySQL root密码 - 设置后台密码
      mysql_user:
        name: root
        password: "{{ mysql_root_password }}"
        login_unix_socket: /var/lib/mysql/mysql.sock
        
    - name: 创建测试页面 - 准备节目单
      copy:
        content: |
          <?php
          echo "<h1>LAMP Stack 部署成功！</h1>";
          echo "<p>就像相声一样，简单而有效</p>";
          phpinfo();
          ?>
        dest: /var/www/html/info.php
        mode: '0644'
        
  handlers:
    - name: restart apache
      systemd:
        name: httpd
        state: restarted
        
    - name: restart mysql
      systemd:
        name: mariadb
        state: restarted
```

### 高级Playbook技巧

```yaml
# advanced-deployment.yml - 高级部署技巧
---
- name: 高级部署示例 - 相声高级班
  hosts: all
  become: yes
  vars_files:
    - vars/secrets.yml  # 加密变量文件
    
  pre_tasks:
    - name: 检查系统状态 - 先看看台下坐了多少人
      debug:
        msg: "主机 {{ inventory_hostname }} 准备就绪"
        
    - name: 确保必要目录存在
      file:
        path: "{{ item }}"
        state: directory
        mode: '0755'
      loop:
        - /opt/apps
        - /var/log/apps
        - /etc/apps/config
        
  tasks:
    - name: 条件部署 - 看菜下饭
      block:
        - name: 部署Web服务器配置
          template:
            src: nginx.conf.j2
            dest: /etc/nginx/nginx.conf
            backup: yes
          when: "'webservers' in group_names"
          notify: reload nginx
          
        - name: 部署数据库配置
          template:
            src: mysql.cnf.j2
            dest: /etc/mysql/mysql.conf.d/custom.cnf
            backup: yes
          when: "'databases' in group_names"
          notify: restart mysql
          
      rescue:
        - name: 配置失败处理 - 救场如救火
          debug:
            msg: "配置失败，启动备用方案"
            
        - name: 恢复默认配置
          copy:
            src: "{{ item }}.backup"
            dest: "{{ item }}"
            remote_src: yes
          loop:
            - /etc/nginx/nginx.conf
            - /etc/mysql/mysql.conf.d/custom.cnf
          ignore_errors: yes
          
      always:
        - name: 记录部署状态 - 无论如何都要有个交代
          lineinfile:
            path: /var/log/deployment.log
            line: "{{ ansible_date_time.iso8601 }} - {{ inventory_hostname }} - {{ ansible_play_name }}"
            create: yes
            
    - name: 滚动更新应用 - 一个一个来，别着急
      block:
        - name: 停止应用服务
          systemd:
            name: myapp
            state: stopped
            
        - name: 更新应用文件
          synchronize:
            src: /tmp/app-release/
            dest: /opt/apps/myapp/
            delete: yes
            
        - name: 启动应用服务
          systemd:
            name: myapp
            state: started
            
        - name: 健康检查 - 看看观众反应
          uri:
            url: "http://{{ ansible_default_ipv4.address }}:8080/health"
            method: GET
          register: health_check
          retries: 5
          delay: 10
          
      when: inventory_hostname == groups['webservers'][0]  # 只在第一台执行
      
  post_tasks:
    - name: 发送通知 - 演出结束，谢幕
      mail:
        to: ops@company.com
        subject: "部署完成 - {{ inventory_hostname }}"
        body: "主机 {{ inventory_hostname }} 部署任务已完成"
      delegate_to: localhost
      run_once: true
      
  handlers:
    - name: reload nginx
      systemd:
        name: nginx
        state: reloaded
        
    - name: restart mysql
      systemd:
        name: mysql
        state: restarted
```

## 自定义模块开发

### Python模块示例

```python
#!/usr/bin/python
# -*- coding: utf-8 -*-

# 自定义模块：system_info.py
# 就像给相声加个新段子一样

from ansible.module_utils.basic import AnsibleModule
import subprocess
import json

def get_system_info():
    """获取系统信息 - 就像报家门一样"""
    try:
        # CPU信息
        cpu_info = subprocess.check_output(
            ["lscpu | grep 'Model name' | awk -F: '{print $2}' | xargs"], 
            shell=True, text=True
        ).strip()
        
        # 内存信息
        mem_info = subprocess.check_output(
            ["free -h | grep Mem | awk '{print $2}'"], 
            shell=True, text=True
        ).strip()
        
        # 磁盘信息
        disk_info = subprocess.check_output(
            ["df -h / | tail -1 | awk '{print $2}'"], 
            shell=True, text=True
        ).strip()
        
        # 网络信息
        network_info = subprocess.check_output(
            ["ip route get 8.8.8.8 | grep -oP 'src \\K\\S+'"], 
            shell=True, text=True
        ).strip()
        
        return {
            'cpu': cpu_info,
            'memory': mem_info,
            'disk': disk_info,
            'ip': network_info,
            'status': 'success'
        }
        
    except Exception as e:
        return {
            'status': 'failed',
            'error': str(e)
        }

def main():
    """主函数 - 就像相声的主线一样"""
    
    # 定义模块参数
    module_args = dict(
        gather_facts=dict(type='bool', required=False, default=True),
        format=dict(type='str', required=False, default='json', 
                   choices=['json', 'text'])
    )
    
    # 创建模块对象
    module = AnsibleModule(
        argument_spec=module_args,
        supports_check_mode=True
    )
    
    # 检查模式
    if module.check_mode:
        module.exit_json(changed=False, msg="检查模式，就像彩排一样")
    
    # 获取参数
    gather_facts = module.params['gather_facts']
    output_format = module.params['format']
    
    if not gather_facts:
        module.exit_json(changed=False, msg="不收集信息，就像沉默的观众")
    
    # 收集系统信息
    result = get_system_info()
    
    if result['status'] == 'failed':
        module.fail_json(msg="收集信息失败：" + result['error'])
    
    # 格式化输出
    if output_format == 'text':
        formatted_result = f"""
系统信息报告（就像节目单一样）：
================================
CPU: {result['cpu']}
内存: {result['memory']}
磁盘: {result['disk']}
IP地址: {result['ip']}
        """
        result['formatted'] = formatted_result
    
    # 返回结果
    module.exit_json(
        changed=False,
        system_info=result,
        msg="系统信息收集完成，就像收工一样圆满"
    )

if __name__ == '__main__':
    main()
```

### 模块使用示例

```yaml
# 使用自定义模块
---
- name: 使用自定义模块收集信息
  hosts: all
  tasks:
    - name: 收集系统信息 - 就像点名一样
      system_info:
        gather_facts: true
        format: text
      register: sys_info
      
    - name: 显示系统信息
      debug:
        msg: "{{ sys_info.system_info.formatted }}"
```

## Roles最佳实践

### Role目录结构

```bash
#!/bin/bash
# 创建标准化Role结构

create_role() {
    local role_name=$1
    
    if [ -z "$role_name" ]; then
        echo "请提供Role名称，就像起艺名一样重要"
        exit 1
    fi
    
    echo "创建Role: $role_name"
    
    mkdir -p roles/$role_name/{tasks,handlers,templates,files,vars,defaults,meta,tests}
    
    # 创建main.yml文件
    cat > roles/$role_name/tasks/main.yml << 'EOF'
---
# tasks file - 主要任务，就像主要段子
- name: 包含具体任务
  include_tasks: install.yml
  tags: install

- name: 包含配置任务  
  include_tasks: configure.yml
  tags: configure

- name: 包含服务任务
  include_tasks: service.yml
  tags: service
EOF

    cat > roles/$role_name/handlers/main.yml << 'EOF'
---
# handlers file - 处理程序，就像掌声一样
- name: restart service
  systemd:
    name: "{{ service_name }}"
    state: restarted
  listen: "restart {{ role_name }}"
EOF

    cat > roles/$role_name/defaults/main.yml << 'EOF'
---
# defaults file - 默认变量，就像基本功一样
service_name: myservice
service_port: 8080
service_user: myuser
service_group: mygroup
EOF

    cat > roles/$role_name/vars/main.yml << 'EOF'
---
# vars file - 变量文件，就像台词本一样
# 高优先级变量在这里定义
EOF

    cat > roles/$role_name/meta/main.yml << 'EOF'
---
# meta file - 元数据，就像演员简介
galaxy_info:
  author: your name
  description: Role description
  company: your company
  license: MIT
  min_ansible_version: 2.9
  
  platforms:
    - name: EL
      versions:
        - 7
        - 8
    - name: Ubuntu
      versions:
        - 18.04
        - 20.04
        
  galaxy_tags:
    - system
    - web
    
dependencies: []
EOF

    echo "Role $role_name 创建完成，现在可以开始表演了"
}

# 使用示例
create_role "nginx"
create_role "mysql"
create_role "monitoring"
```

### 复杂Role示例

```yaml
# roles/nginx/tasks/main.yml
---
- name: 安装Nginx - 搭建舞台
  package:
    name: nginx
    state: present
  tags: install

- name: 创建配置目录
  file:
    path: "{{ item }}"
    state: directory
    mode: '0755'
  loop:
    - /etc/nginx/conf.d
    - /var/log/nginx
    - /var/www/html
  tags: configure

- name: 部署主配置文件
  template:
    src: nginx.conf.j2
    dest: /etc/nginx/nginx.conf
    backup: yes
    validate: 'nginx -t -c %s'
  notify: restart nginx
  tags: configure

- name: 部署虚拟主机配置
  template:
    src: vhost.conf.j2
    dest: "/etc/nginx/conf.d/{{ item.name }}.conf"
  loop: "{{ nginx_vhosts }}"
  notify: reload nginx
  tags: configure

- name: 启动并启用Nginx
  systemd:
    name: nginx
    state: started
    enabled: yes
  tags: service

- name: 配置防火墙
  firewalld:
    service: http
    permanent: yes
    state: enabled
    immediate: yes
  when: ansible_os_family == "RedHat"
  tags: configure
```

## 企业级最佳实践

### 目录结构规范

```bash
ansible-project/
├── inventories/
│   ├── production/
│   │   ├── hosts
│   │   └── group_vars/
│   ├── staging/
│   │   ├── hosts
│   │   └── group_vars/
│   └── development/
│       ├── hosts
│       └── group_vars/
├── roles/
├── playbooks/
├── group_vars/
├── host_vars/
├── files/
├── templates/
├── vault/
└── scripts/
```

### 安全管理

```bash
#!/bin/bash
# Ansible Vault管理脚本 - 就像保险箱一样

# 创建加密文件
create_vault() {
    local env=$1
    local file_name=$2
    
    echo "创建加密文件：$file_name"
    ansible-vault create "vault/${env}/${file_name}.yml"
}

# 编辑加密文件
edit_vault() {
    local env=$1
    local file_name=$2
    
    echo "编辑加密文件：$file_name"
    ansible-vault edit "vault/${env}/${file_name}.yml"
}

# 查看加密文件
view_vault() {
    local env=$1
    local file_name=$2
    
    echo "查看加密文件：$file_name"
    ansible-vault view "vault/${env}/${file_name}.yml"
}

# 重新加密
rekey_vault() {
    local env=$1
    
    echo "重新加密 $env 环境的所有文件"
    find "vault/${env}" -name "*.yml" -exec ansible-vault rekey {} \;
}

# 使用示例
case "$1" in
    "create")
        create_vault "$2" "$3"
        ;;
    "edit")
        edit_vault "$2" "$3"
        ;;
    "view")
        view_vault "$2" "$3"
        ;;
    "rekey")
        rekey_vault "$2"
        ;;
    *)
        echo "用法: $0 {create|edit|view|rekey} [env] [filename]"
        echo "就像说相声要有个规矩一样"
        ;;
esac
```

### 持续集成集成

```yaml
# .gitlab-ci.yml - GitLab CI集成
stages:
  - validate
  - test
  - deploy

variables:
  ANSIBLE_HOST_KEY_CHECKING: "False"
  ANSIBLE_STDOUT_CALLBACK: "yaml"

validate_syntax:
  stage: validate
  script:
    - ansible-playbook --syntax-check playbooks/*.yml
    - ansible-lint playbooks/
  only:
    - merge_requests
    - master

test_playbooks:
  stage: test
  script:
    - ansible-playbook --check playbooks/site.yml -i inventories/staging/
  only:
    - merge_requests

deploy_staging:
  stage: deploy
  script:
    - ansible-playbook playbooks/site.yml -i inventories/staging/
  only:
    - master
  environment:
    name: staging

deploy_production:
  stage: deploy
  script:
    - ansible-playbook playbooks/site.yml -i inventories/production/
  only:
    - tags
  when: manual
  environment:
    name: production
```

## 性能优化与监控

### 性能优化脚本

```bash
#!/bin/bash
# Ansible性能优化脚本

optimize_ansible() {
    echo "开始优化Ansible性能，就像调试相声节奏一样"
    
    # 优化SSH连接
    cat >> ~/.ssh/config << 'EOF'
Host *
    ControlMaster auto
    ControlPath /tmp/ssh-%r@%h:%p
    ControlPersist 10m
    ServerAliveInterval 60
    ServerAliveCountMax 3
    Compression yes
EOF

    # 优化Ansible配置
    cat >> /etc/ansible/ansible.cfg << 'EOF'

# 性能优化配置
[defaults]
gathering = smart
fact_caching = jsonfile
fact_caching_connection = /tmp/facts_cache
fact_caching_timeout = 86400
forks = 20
host_key_checking = False
pipelining = True

[ssh_connection]
ssh_args = -C -o ControlMaster=auto -o ControlPersist=60s -o PreferredAuthentications=publickey
control_path = /tmp/ansible-ssh-%%h-%%p-%%r
retries = 3
EOF

    echo "性能优化完成，现在运行如飞"
}

# 监控脚本
monitor_ansible() {
    echo "监控Ansible执行情况"
    
    # 创建监控目录
    mkdir -p /var/log/ansible/metrics
    
    # 执行时间监控
    cat > /usr/local/bin/ansible-monitor.sh << 'EOF'
#!/bin/bash
# Ansible执行监控

LOG_DIR="/var/log/ansible/metrics"
DATE=$(date +%Y%m%d)

# 监控函数
monitor_execution() {
    local playbook=$1
    local inventory=$2
    local start_time=$(date +%s)
    
    echo "开始执行：$playbook"
    
    # 执行playbook并记录输出
    ansible-playbook "$playbook" -i "$inventory" \
        --callback-plugins=profile_tasks \
        > "$LOG_DIR/execution_${DATE}.log" 2>&1
    
    local end_time=$(date +%s)
    local duration=$((end_time - start_time))
    
    # 记录执行时间
    echo "$(date): $playbook 执行时间: ${duration}秒" >> "$LOG_DIR/timing_${DATE}.log"
    
    # 分析慢任务
    grep "SLOW" "$LOG_DIR/execution_${DATE}.log" >> "$LOG_DIR/slow_tasks_${DATE}.log"
}

# 使用示例
monitor_execution "$1" "$2"
EOF

    chmod +x /usr/local/bin/ansible-monitor.sh
    
    echo "监控脚本部署完成"
}

# 主函数
main() {
    optimize_ansible
    monitor_ansible
    echo "Ansible优化和监控配置完成，现在就像专业相声演员一样顺畅"
}

main "$@"
```

---

> 这Ansible就像说相声一样，看起来简单，做好了不容易。但是掌握了这些技巧，您就是运维界的相声大师了。记住，自动化不是为了炫技，而是为了让运维工作变得更轻松、更可靠。就像相声要让观众开心一样，Ansible要让运维工程师省心。

## 总结

1. **基础安装**：就像学相声要先练基本功
2. **Playbook编写**：如同编排一场精彩的相声
3. **模块开发**：给Ansible加新段子
4. **Roles管理**：标准化的表演套路
5. **企业实践**：专业化的舞台管理
6. **性能优化**：让演出更加流畅

掌握了这些，您就能用Ansible把复杂的运维工作变成简单而有趣的自动化表演了！
