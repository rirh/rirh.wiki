# Kubernetes集群管理与运维

> 话说这Kubernetes啊，就像相声界的大班主，管着一台台戏，协调着各路演员。今天咱就聊聊怎么当好这个K8s班主，让集群里的容器们都听话干活。

## K8s企业级集群架构

### 高可用集群部署

企业级K8s集群，那得是三台戏都能同时开演的那种：

```bash
#!/bin/bash
# Kubernetes企业级高可用集群部署脚本

# 集群架构配置
setup_cluster_architecture() {
    echo "设计K8s高可用架构，就像搭建大剧院"
    
    # 定义集群节点
    declare -A MASTER_NODES=(
        ["k8s-master-01"]="192.168.1.10"
        ["k8s-master-02"]="192.168.1.11"
        ["k8s-master-03"]="192.168.1.12"
    )
    
    declare -A WORKER_NODES=(
        ["k8s-worker-01"]="192.168.1.20"
        ["k8s-worker-02"]="192.168.1.21"
        ["k8s-worker-03"]="192.168.1.22"
        ["k8s-worker-04"]="192.168.1.23"
    )
    
    # 负载均衡器配置
    LB_VIP="192.168.1.100"
    LB_PORT="6443"
    
    # 集群网络配置
    CLUSTER_CIDR="10.244.0.0/16"
    SERVICE_CIDR="10.96.0.0/12"
    POD_SUBNET="10.244.0.0/16"
    
    echo "集群架构配置完成"
}

# 系统环境准备
prepare_system_environment() {
    echo "准备系统环境，万事开头难"
    
    # 系统要求检查
    check_system_requirements() {
        echo "检查系统要求"
        
        # 检查操作系统
        if [ ! -f /etc/os-release ]; then
            echo "错误：无法识别操作系统"
            exit 1
        fi
        
        # 检查内核版本
        kernel_version=$(uname -r | cut -d. -f1-2)
        if [ "$(printf '%s\n' "4.19" "$kernel_version" | sort -V | head -n1)" != "4.19" ]; then
            echo "警告：建议内核版本 >= 4.19"
        fi
        
        # 检查资源要求
        memory_gb=$(free -g | awk '/^Mem:/{print $2}')
        cpu_cores=$(nproc)
        
        if [ "$memory_gb" -lt 4 ]; then
            echo "错误：内存不足4GB"
            exit 1
        fi
        
        if [ "$cpu_cores" -lt 2 ]; then
            echo "错误：CPU核心数不足2个"
            exit 1
        fi
        
        echo "系统要求检查通过"
    }
    
    # 禁用防火墙和SELinux
    disable_firewall_selinux() {
        echo "配置防火墙和SELinux"
        
        # 禁用防火墙
        if systemctl is-active --quiet firewalld; then
            systemctl stop firewalld
            systemctl disable firewalld
        fi
        
        if systemctl is-active --quiet ufw; then
            systemctl stop ufw
            systemctl disable ufw
        fi
        
        # 禁用SELinux
        if [ -f /etc/selinux/config ]; then
            sed -i 's/SELINUX=enforcing/SELINUX=disabled/' /etc/selinux/config
            setenforce 0 2>/dev/null || true
        fi
        
        echo "防火墙和SELinux配置完成"
    }
    
    # 配置内核参数
    configure_kernel_parameters() {
        echo "配置内核参数"
        
        # 加载必要模块
        cat > /etc/modules-load.d/k8s.conf << 'EOF'
overlay
br_netfilter
EOF
        
        modprobe overlay
        modprobe br_netfilter
        
        # 配置系统参数
        cat > /etc/sysctl.d/k8s.conf << 'EOF'
# Kubernetes网络配置
net.bridge.bridge-nf-call-iptables = 1
net.bridge.bridge-nf-call-ip6tables = 1
net.ipv4.ip_forward = 1

# 性能优化
vm.swappiness = 1
vm.overcommit_memory = 1
vm.panic_on_oom = 0
fs.inotify.max_user_watches = 1048576
fs.file-max = 52706963
fs.nr_open = 52706963
net.netfilter.nf_conntrack_max = 2310720

# 网络优化
net.ipv4.tcp_keepalive_time = 600
net.ipv4.tcp_keepalive_probes = 3
net.ipv4.tcp_keepalive_intvl = 15
net.core.rmem_default = 262144
net.core.rmem_max = 16777216
net.core.wmem_default = 262144
net.core.wmem_max = 16777216
net.ipv4.tcp_rmem = 4096 4096 16777216
net.ipv4.tcp_wmem = 4096 4096 16777216
EOF
        
        # 应用参数
        sysctl --system
        
        echo "内核参数配置完成"
    }
    
    # 禁用swap
    disable_swap() {
        echo "禁用swap分区"
        
        # 临时禁用
        swapoff -a
        
        # 永久禁用
        sed -i '/swap/d' /etc/fstab
        
        echo "swap分区已禁用"
    }
    
    # 配置时间同步
    configure_time_sync() {
        echo "配置时间同步"
        
        # 安装chrony
        if [ -f /etc/redhat-release ]; then
            yum install -y chrony
        else
            apt-get update
            apt-get install -y chrony
        fi
        
        # 配置时间服务器
        cat > /etc/chrony.conf << 'EOF'
server ntp.aliyun.com iburst
server time1.cloud.tencent.com iburst
server ntp.ubuntu.com iburst

driftfile /var/lib/chrony/drift
makestep 1.0 3
rtcsync
EOF
        
        # 启动并启用chronyd
        systemctl enable chronyd
        systemctl start chronyd
        
        echo "时间同步配置完成"
    }
    
    check_system_requirements
    disable_firewall_selinux
    configure_kernel_parameters
    disable_swap
    configure_time_sync
}

# 安装容器运行时
install_container_runtime() {
    echo "安装容器运行时，演员得有舞台"
    
    local runtime=${1:-"containerd"}
    
    case "$runtime" in
        "containerd")
            install_containerd
            ;;
        "cri-o")
            install_crio
            ;;
        "docker")
            install_docker_for_k8s
            ;;
        *)
            echo "不支持的容器运行时: $runtime"
            exit 1
            ;;
    esac
}

# 安装containerd
install_containerd() {
    echo "安装containerd"
    
    # 安装依赖
    if [ -f /etc/redhat-release ]; then
        yum install -y yum-utils device-mapper-persistent-data lvm2
        yum-config-manager --add-repo https://download.docker.com/linux/centos/docker-ce.repo
        yum install -y containerd.io
    else
        apt-get update
        apt-get install -y apt-transport-https ca-certificates curl gnupg lsb-release
        curl -fsSL https://download.docker.com/linux/ubuntu/gpg | gpg --dearmor -o /usr/share/keyrings/docker-archive-keyring.gpg
        echo "deb [arch=amd64 signed-by=/usr/share/keyrings/docker-archive-keyring.gpg] https://download.docker.com/linux/ubuntu $(lsb_release -cs) stable" | tee /etc/apt/sources.list.d/docker.list > /dev/null
        apt-get update
        apt-get install -y containerd.io
    fi
    
    # 配置containerd
    mkdir -p /etc/containerd
    containerd config default > /etc/containerd/config.toml
    
    # 修改配置以支持systemd cgroup
    sed -i 's/SystemdCgroup = false/SystemdCgroup = true/' /etc/containerd/config.toml
    
    # 配置镜像加速
    cat >> /etc/containerd/config.toml << 'EOF'

[plugins."io.containerd.grpc.v1.cri".registry.mirrors]
  [plugins."io.containerd.grpc.v1.cri".registry.mirrors."docker.io"]
    endpoint = ["https://mirror.ccs.tencentyun.com", "https://dockerhub.azk8s.cn"]
  [plugins."io.containerd.grpc.v1.cri".registry.mirrors."k8s.gcr.io"]
    endpoint = ["https://registry.aliyuncs.com/google_containers"]
  [plugins."io.containerd.grpc.v1.cri".registry.mirrors."gcr.io"]
    endpoint = ["https://gcr.azk8s.cn"]
  [plugins."io.containerd.grpc.v1.cri".registry.mirrors."quay.io"]
    endpoint = ["https://quay.azk8s.cn"]
EOF
    
    # 启动containerd
    systemctl enable containerd
    systemctl start containerd
    
    echo "containerd安装完成"
}

# 安装Kubernetes组件
install_kubernetes_components() {
    echo "安装Kubernetes组件，主角登场了"
    
    local k8s_version=${1:-"1.28.0"}
    
    # 添加Kubernetes仓库
    setup_k8s_repository() {
        echo "配置Kubernetes仓库"
        
        if [ -f /etc/redhat-release ]; then
            # CentOS/RHEL
            cat > /etc/yum.repos.d/kubernetes.repo << 'EOF'
[kubernetes]
name=Kubernetes
baseurl=https://mirrors.aliyun.com/kubernetes/yum/repos/kubernetes-el7-x86_64/
enabled=1
gpgcheck=1
repo_gpgcheck=1
gpgkey=https://mirrors.aliyun.com/kubernetes/yum/doc/yum-key.gpg https://mirrors.aliyun.com/kubernetes/yum/doc/rpm-package-key.gpg
EOF
        else
            # Ubuntu/Debian
            curl -s https://mirrors.aliyun.com/kubernetes/apt/doc/apt-key.gpg | apt-key add -
            
            cat > /etc/apt/sources.list.d/kubernetes.list << 'EOF'
deb https://mirrors.aliyun.com/kubernetes/apt/ kubernetes-xenial main
EOF
            
            apt-get update
        fi
        
        echo "Kubernetes仓库配置完成"
    }
    
    # 安装K8s组件
    install_k8s_packages() {
        echo "安装Kubernetes组件包"
        
        if [ -f /etc/redhat-release ]; then
            if [ "$k8s_version" = "latest" ]; then
                yum install -y kubelet kubeadm kubectl
            else
                yum install -y kubelet-$k8s_version kubeadm-$k8s_version kubectl-$k8s_version
            fi
        else
            if [ "$k8s_version" = "latest" ]; then
                apt-get install -y kubelet kubeadm kubectl
            else
                apt-get install -y kubelet=$k8s_version-00 kubeadm=$k8s_version-00 kubectl=$k8s_version-00
            fi
            
            # 防止自动更新
            apt-mark hold kubelet kubeadm kubectl
        fi
        
        echo "Kubernetes组件安装完成"
    }
    
    # 配置kubelet
    configure_kubelet() {
        echo "配置kubelet"
        
        # 创建kubelet配置目录
        mkdir -p /etc/kubernetes/kubelet
        
        # 配置kubelet启动参数
        cat > /etc/default/kubelet << 'EOF'
KUBELET_EXTRA_ARGS="--cgroup-driver=systemd --container-runtime=remote --container-runtime-endpoint=unix:///var/run/containerd/containerd.sock"
EOF
        
        # 启用kubelet
        systemctl enable kubelet
        
        echo "kubelet配置完成"
    }
    
    setup_k8s_repository
    install_k8s_packages
    configure_kubelet
}

# 初始化第一个Master节点
init_first_master() {
    echo "初始化第一个Master节点，选出班长"
    
    # 创建kubeadm配置文件
    create_kubeadm_config() {
        echo "创建kubeadm配置文件"
        
        cat > /etc/kubernetes/kubeadm-config.yaml << EOF
apiVersion: kubeadm.k8s.io/v1beta3
kind: InitConfiguration
localAPIEndpoint:
  advertiseAddress: ${MASTER_NODES["k8s-master-01"]}
  bindPort: 6443
nodeRegistration:
  criSocket: unix:///var/run/containerd/containerd.sock
  kubeletExtraArgs:
    cgroup-driver: systemd
---
apiVersion: kubeadm.k8s.io/v1beta3
kind: ClusterConfiguration
kubernetesVersion: v1.28.0
clusterName: production-cluster
controlPlaneEndpoint: "${LB_VIP}:${LB_PORT}"
networking:
  serviceSubnet: "${SERVICE_CIDR}"
  podSubnet: "${POD_SUBNET}"
  dnsDomain: cluster.local
apiServer:
  certSANs:
  - "${LB_VIP}"
  - "k8s-master-01"
  - "k8s-master-02"
  - "k8s-master-03"
  - "${MASTER_NODES["k8s-master-01"]}"
  - "${MASTER_NODES["k8s-master-02"]}"
  - "${MASTER_NODES["k8s-master-03"]}"
  extraArgs:
    authorization-mode: Node,RBAC
    enable-admission-plugins: NamespaceLifecycle,LimitRanger,ServiceAccount,DefaultStorageClass,DefaultTolerationSeconds,NodeRestriction,ResourceQuota,PodSecurityPolicy
    audit-log-maxage: "30"
    audit-log-maxbackup: "3"
    audit-log-maxsize: "100"
    audit-log-path: /var/log/audit.log
etcd:
  local:
    dataDir: /var/lib/etcd
    extraArgs:
      listen-metrics-urls: http://0.0.0.0:2381
controllerManager:
  extraArgs:
    bind-address: 0.0.0.0
scheduler:
  extraArgs:
    bind-address: 0.0.0.0
---
apiVersion: kubelet.config.k8s.io/v1beta1
kind: KubeletConfiguration
cgroupDriver: systemd
failSwapOn: false
authentication:
  anonymous:
    enabled: false
  webhook:
    enabled: true
authorization:
  mode: Webhook
clusterDNS:
- 10.96.0.10
clusterDomain: cluster.local
runtimeRequestTimeout: "15m"
---
apiVersion: kubeproxy.config.k8s.io/v1alpha1
kind: KubeProxyConfiguration
mode: ipvs
ipvs:
  strictARP: true
EOF
        
        echo "kubeadm配置文件创建完成"
    }
    
    # 执行集群初始化
    execute_cluster_init() {
        echo "执行集群初始化"
        
        # 预拉取镜像
        kubeadm config images pull --config=/etc/kubernetes/kubeadm-config.yaml
        
        # 初始化集群
        kubeadm init --config=/etc/kubernetes/kubeadm-config.yaml --upload-certs
        
        # 配置kubectl
        mkdir -p $HOME/.kube
        cp -i /etc/kubernetes/admin.conf $HOME/.kube/config
        chown $(id -u):$(id -g) $HOME/.kube/config
        
        echo "集群初始化完成"
    }
    
    # 保存join信息
    save_join_info() {
        echo "保存加入集群的信息"
        
        # 获取worker节点join命令
        kubeadm token create --print-join-command > /tmp/worker-join-command.sh
        
        # 获取master节点join命令
        echo "# Master节点加入命令:" > /tmp/master-join-command.sh
        echo "# 1. 复制证书:" >> /tmp/master-join-command.sh
        echo "kubeadm init phase upload-certs --upload-certs" >> /tmp/master-join-command.sh
        echo "# 2. 加入集群:" >> /tmp/master-join-command.sh
        kubeadm token create --print-join-command --certificate-key $(kubeadm init phase upload-certs --upload-certs 2>/dev/null | tail -1) >> /tmp/master-join-command.sh
        
        chmod +x /tmp/worker-join-command.sh
        chmod +x /tmp/master-join-command.sh
        
        echo "加入信息已保存到 /tmp/worker-join-command.sh 和 /tmp/master-join-command.sh"
    }
    
    create_kubeadm_config
    execute_cluster_init
    save_join_info
}

# 配置负载均衡器
setup_load_balancer() {
    echo "配置负载均衡器，流量指挥官"
    
    # 安装HAProxy
    install_haproxy() {
        echo "安装HAProxy"
        
        if [ -f /etc/redhat-release ]; then
            yum install -y haproxy keepalived
        else
            apt-get update
            apt-get install -y haproxy keepalived
        fi
        
        echo "HAProxy安装完成"
    }
    
    # 配置HAProxy
    configure_haproxy() {
        echo "配置HAProxy"
        
        # 备份原配置
        cp /etc/haproxy/haproxy.cfg /etc/haproxy/haproxy.cfg.bak
        
        # 创建新配置
        cat > /etc/haproxy/haproxy.cfg << EOF
global
    log 127.0.0.1:514 local0
    chroot /var/lib/haproxy
    stats socket /run/haproxy/admin.sock mode 660 level admin
    stats timeout 30s
    user haproxy
    group haproxy
    daemon

defaults
    mode http
    log global
    option httplog
    option dontlognull
    option redispatch
    retries 3
    timeout http-request 10s
    timeout queue 1m
    timeout connect 10s
    timeout client 1m
    timeout server 1m
    timeout http-keep-alive 10s
    timeout check 10s
    maxconn 3000

# Kubernetes API Server
frontend k8s-api
    bind ${LB_VIP}:${LB_PORT}
    mode tcp
    option tcplog
    default_backend k8s-api-backend

backend k8s-api-backend
    mode tcp
    balance roundrobin
    option tcp-check
EOF

        # 添加master节点
        for node in "${!MASTER_NODES[@]}"; do
            echo "    server $node ${MASTER_NODES[$node]}:6443 check inter 2000 rise 2 fall 3" >> /etc/haproxy/haproxy.cfg
        done
        
        cat >> /etc/haproxy/haproxy.cfg << 'EOF'

# HAProxy统计页面
frontend stats
    bind *:8404
    stats enable
    stats uri /stats
    stats refresh 30s
    stats admin if TRUE
EOF
        
        echo "HAProxy配置完成"
    }
    
    # 配置Keepalived
    configure_keepalived() {
        echo "配置Keepalived"
        
        local node_priority=100
        local state="MASTER"
        
        # 根据节点调整优先级
        case "$(hostname)" in
            "k8s-master-01") node_priority=100; state="MASTER" ;;
            "k8s-master-02") node_priority=90; state="BACKUP" ;;
            "k8s-master-03") node_priority=80; state="BACKUP" ;;
        esac
        
        cat > /etc/keepalived/keepalived.conf << EOF
global_defs {
    router_id $(hostname)
}

vrrp_script chk_haproxy {
    script "/usr/bin/killall -0 haproxy"
    interval 2
    weight 2
    fall 3
    rise 2
}

vrrp_instance VI_1 {
    state $state
    interface eth0
    virtual_router_id 51
    priority $node_priority
    advert_int 1
    authentication {
        auth_type PASS
        auth_pass k8s-ha-pass
    }
    virtual_ipaddress {
        ${LB_VIP}
    }
    track_script {
        chk_haproxy
    }
}
EOF
        
        echo "Keepalived配置完成"
    }
    
    # 启动服务
    start_lb_services() {
        echo "启动负载均衡服务"
        
        # 启动并启用HAProxy
        systemctl enable haproxy
        systemctl start haproxy
        
        # 启动并启用Keepalived
        systemctl enable keepalived
        systemctl start keepalived
        
        # 检查服务状态
        systemctl status haproxy --no-pager
        systemctl status keepalived --no-pager
        
        echo "负载均衡服务启动完成"
    }
    
    install_haproxy
    configure_haproxy
    configure_keepalived
    start_lb_services
}

# 安装网络插件
install_network_plugin() {
    echo "安装网络插件，搭建通信网络"
    
    local plugin=${1:-"flannel"}
    
    case "$plugin" in
        "flannel")
            install_flannel
            ;;
        "calico")
            install_calico
            ;;
        "cilium")
            install_cilium
            ;;
        *)
            echo "不支持的网络插件: $plugin"
            exit 1
            ;;
    esac
}

# 安装Flannel网络插件
install_flannel() {
    echo "安装Flannel网络插件"
    
    # 下载Flannel配置
    curl -o /tmp/flannel.yaml https://raw.githubusercontent.com/flannel-io/flannel/master/Documentation/kube-flannel.yml
    
    # 修改网络配置
    sed -i "s|10.244.0.0/16|$POD_SUBNET|g" /tmp/flannel.yaml
    
    # 应用配置
    kubectl apply -f /tmp/flannel.yaml
    
    echo "Flannel网络插件安装完成"
}

# 安装Calico网络插件
install_calico() {
    echo "安装Calico网络插件"
    
    # 下载Calico配置
    curl -o /tmp/calico.yaml https://raw.githubusercontent.com/projectcalico/calico/v3.26.0/manifests/calico.yaml
    
    # 修改网络配置
    sed -i "s|192.168.0.0/16|$POD_SUBNET|g" /tmp/calico.yaml
    
    # 应用配置
    kubectl apply -f /tmp/calico.yaml
    
    echo "Calico网络插件安装完成"
}

# 集群验证和测试
verify_cluster() {
    echo "验证集群状态，检验成果"
    
    # 检查节点状态
    check_nodes() {
        echo "检查节点状态"
        
        kubectl get nodes -o wide
        
        # 等待所有节点Ready
        echo "等待节点就绪..."
        kubectl wait --for=condition=Ready nodes --all --timeout=300s
        
        echo "节点状态检查完成"
    }
    
    # 检查系统Pod
    check_system_pods() {
        echo "检查系统Pod状态"
        
        kubectl get pods -n kube-system -o wide
        
        # 等待所有Pod运行
        echo "等待系统Pod就绪..."
        kubectl wait --for=condition=Ready pods --all -n kube-system --timeout=300s
        
        echo "系统Pod状态检查完成"
    }
    
    # 运行测试Pod
    run_test_deployment() {
        echo "运行测试部署"
        
        # 创建测试部署
        cat > /tmp/test-deployment.yaml << 'EOF'
apiVersion: apps/v1
kind: Deployment
metadata:
  name: nginx-test
  namespace: default
spec:
  replicas: 3
  selector:
    matchLabels:
      app: nginx-test
  template:
    metadata:
      labels:
        app: nginx-test
    spec:
      containers:
      - name: nginx
        image: nginx:1.20
        ports:
        - containerPort: 80
        resources:
          requests:
            memory: "64Mi"
            cpu: "50m"
          limits:
            memory: "128Mi"
            cpu: "100m"
---
apiVersion: v1
kind: Service
metadata:
  name: nginx-test-service
  namespace: default
spec:
  selector:
    app: nginx-test
  ports:
  - port: 80
    targetPort: 80
  type: ClusterIP
EOF
        
        # 部署测试应用
        kubectl apply -f /tmp/test-deployment.yaml
        
        # 等待部署完成
        kubectl wait --for=condition=Available deployment/nginx-test --timeout=300s
        
        # 测试服务连通性
        echo "测试服务连通性"
        kubectl run test-pod --image=busybox --rm -it --restart=Never -- wget -qO- nginx-test-service
        
        # 清理测试资源
        kubectl delete -f /tmp/test-deployment.yaml
        
        echo "测试部署验证完成"
    }
    
    check_nodes
    check_system_pods
    run_test_deployment
}

# 主函数
main() {
    echo "开始部署Kubernetes高可用集群"
    
    case "$1" in
        "prepare")
            setup_cluster_architecture
            prepare_system_environment
            ;;
        "runtime")
            install_container_runtime "$2"
            ;;
        "k8s")
            install_kubernetes_components "$2"
            ;;
        "init")
            init_first_master
            ;;
        "lb")
            setup_load_balancer
            ;;
        "network")
            install_network_plugin "$2"
            ;;
        "verify")
            verify_cluster
            ;;
        "full")
            setup_cluster_architecture
            prepare_system_environment
            install_container_runtime "containerd"
            install_kubernetes_components "1.28.0"
            init_first_master
            install_network_plugin "flannel"
            verify_cluster
            ;;
        *)
            echo "用法: $0 {prepare|runtime|k8s|init|lb|network|verify|full} [参数]"
            echo "prepare: 准备环境"
            echo "runtime [containerd|cri-o|docker]: 安装容器运行时"
            echo "k8s [version]: 安装Kubernetes组件"
            echo "init: 初始化第一个Master节点"
            echo "lb: 配置负载均衡器"
            echo "network [flannel|calico|cilium]: 安装网络插件"
            echo "verify: 验证集群"
            echo "full: 完整部署"
            ;;
    esac
}

main "$@"
```

## K8s应用部署与管理

### 高级部署策略

```yaml
# 蓝绿部署示例
apiVersion: argoproj.io/v1alpha1
kind: Rollout
metadata:
  name: web-app-rollout
  namespace: production
spec:
  replicas: 10
  strategy:
    blueGreen:
      activeService: web-app-active
      previewService: web-app-preview
      autoPromotionEnabled: false
      scaleDownDelaySeconds: 30
      prePromotionAnalysis:
        templates:
        - templateName: success-rate
        args:
        - name: service-name
          value: web-app-preview
      postPromotionAnalysis:
        templates:
        - templateName: success-rate
        args:
        - name: service-name
          value: web-app-active
  selector:
    matchLabels:
      app: web-app
  template:
    metadata:
      labels:
        app: web-app
    spec:
      containers:
      - name: web-app
        image: web-app:v2.0.0
        ports:
        - containerPort: 8080
        resources:
          requests:
            memory: "256Mi"
            cpu: "200m"
          limits:
            memory: "512Mi"
            cpu: "500m"
        livenessProbe:
          httpGet:
            path: /health
            port: 8080
          initialDelaySeconds: 30
          periodSeconds: 10
        readinessProbe:
          httpGet:
            path: /ready
            port: 8080
          initialDelaySeconds: 5
          periodSeconds: 5

---
# 金丝雀部署示例
apiVersion: argoproj.io/v1alpha1
kind: Rollout
metadata:
  name: api-service-rollout
  namespace: production
spec:
  replicas: 20
  strategy:
    canary:
      steps:
      - setWeight: 10
      - pause: {duration: 30s}
      - setWeight: 20
      - pause: {duration: 30s}
      - analysis:
          templates:
          - templateName: error-rate
          args:
          - name: service-name
            value: api-service
      - setWeight: 50
      - pause: {duration: 60s}
      - setWeight: 100
      canaryService: api-service-canary
      stableService: api-service-stable
      trafficRouting:
        nginx:
          stableIngress: api-service-ingress
          additionalIngressAnnotations:
            canary-by-header: X-Canary
            canary-by-header-value: always
  selector:
    matchLabels:
      app: api-service
  template:
    metadata:
      labels:
        app: api-service
    spec:
      containers:
      - name: api-service
        image: api-service:v1.5.0
        ports:
        - containerPort: 8080
        env:
        - name: ENV
          value: "production"
        resources:
          requests:
            memory: "512Mi"
            cpu: "300m"
          limits:
            memory: "1Gi"
            cpu: "1000m"
```

### 存储管理配置

```yaml
# StorageClass定义
apiVersion: storage.k8s.io/v1
kind: StorageClass
metadata:
  name: fast-ssd
  annotations:
    storageclass.kubernetes.io/is-default-class: "false"
provisioner: kubernetes.io/aws-ebs
parameters:
  type: gp3
  iops: "3000"
  throughput: "125"
  encrypted: "true"
allowVolumeExpansion: true
volumeBindingMode: WaitForFirstConsumer
reclaimPolicy: Retain

---
# PVC示例
apiVersion: v1
kind: PersistentVolumeClaim
metadata:
  name: mysql-pvc
  namespace: database
spec:
  accessModes:
    - ReadWriteOnce
  storageClassName: fast-ssd
  resources:
    requests:
      storage: 100Gi

---
# StatefulSet with Persistent Storage
apiVersion: apps/v1
kind: StatefulSet
metadata:
  name: mysql-cluster
  namespace: database
spec:
  serviceName: mysql-headless
  replicas: 3
  selector:
    matchLabels:
      app: mysql
  template:
    metadata:
      labels:
        app: mysql
    spec:
      containers:
      - name: mysql
        image: mysql:8.0
        env:
        - name: MYSQL_ROOT_PASSWORD
          valueFrom:
            secretKeyRef:
              name: mysql-secret
              key: root-password
        ports:
        - containerPort: 3306
        volumeMounts:
        - name: mysql-data
          mountPath: /var/lib/mysql
        - name: mysql-config
          mountPath: /etc/mysql/conf.d
        resources:
          requests:
            memory: "2Gi"
            cpu: "1000m"
          limits:
            memory: "4Gi"
            cpu: "2000m"
      volumes:
      - name: mysql-config
        configMap:
          name: mysql-config
  volumeClaimTemplates:
  - metadata:
      name: mysql-data
    spec:
      accessModes: [ "ReadWriteOnce" ]
      storageClassName: fast-ssd
      resources:
        requests:
          storage: 200Gi
```

## 集群监控与告警

### Prometheus监控栈部署

```bash
#!/bin/bash
# Kubernetes监控栈部署脚本

deploy_monitoring_stack() {
    echo "部署K8s监控栈，全方位监控"
    
    # 创建监控命名空间
    create_monitoring_namespace() {
        echo "创建监控命名空间"
        
        kubectl create namespace monitoring --dry-run=client -o yaml | kubectl apply -f -
        
        echo "监控命名空间创建完成"
    }
    
    # 部署Prometheus Operator
    deploy_prometheus_operator() {
        echo "部署Prometheus Operator"
        
        # 添加Prometheus Operator Helm仓库
        helm repo add prometheus-community https://prometheus-community.github.io/helm-charts
        helm repo update
        
        # 创建values文件
        cat > /tmp/prometheus-operator-values.yaml << 'EOF'
prometheus:
  prometheusSpec:
    retention: 30d
    storageSpec:
      volumeClaimTemplate:
        spec:
          storageClassName: fast-ssd
          accessModes: ["ReadWriteOnce"]
          resources:
            requests:
              storage: 100Gi
    resources:
      requests:
        memory: 2Gi
        cpu: 1000m
      limits:
        memory: 4Gi
        cpu: 2000m

grafana:
  enabled: true
  adminPassword: admin123
  persistence:
    enabled: true
    storageClassName: fast-ssd
    size: 10Gi
  grafana.ini:
    security:
      allow_embedding: true
    auth.anonymous:
      enabled: true
      org_role: Viewer

alertmanager:
  alertmanagerSpec:
    storage:
      volumeClaimTemplate:
        spec:
          storageClassName: fast-ssd
          accessModes: ["ReadWriteOnce"]
          resources:
            requests:
              storage: 10Gi

nodeExporter:
  enabled: true

kubeStateMetrics:
  enabled: true

kubelet:
  enabled: true
  serviceMonitor:
    https: true
EOF
        
        # 部署监控栈
        helm install prometheus-stack prometheus-community/kube-prometheus-stack \
            --namespace monitoring \
            --values /tmp/prometheus-operator-values.yaml \
            --version 45.7.1
        
        echo "Prometheus Operator部署完成"
    }
    
    # 配置ServiceMonitor
    configure_service_monitors() {
        echo "配置ServiceMonitor"
        
        # API Server监控
        cat > /tmp/apiserver-servicemonitor.yaml << 'EOF'
apiVersion: monitoring.coreos.com/v1
kind: ServiceMonitor
metadata:
  name: kubernetes-apiserver
  namespace: monitoring
  labels:
    app.kubernetes.io/name: apiserver
spec:
  endpoints:
  - bearerTokenFile: /var/run/secrets/kubernetes.io/serviceaccount/token
    interval: 30s
    port: https
    scheme: https
    tlsConfig:
      caFile: /var/run/secrets/kubernetes.io/serviceaccount/ca.crt
      serverName: kubernetes
      insecureSkipVerify: false
  jobLabel: component
  namespaceSelector:
    matchNames:
    - default
  selector:
    matchLabels:
      component: apiserver
      provider: kubernetes
EOF
        
        kubectl apply -f /tmp/apiserver-servicemonitor.yaml
        
        echo "ServiceMonitor配置完成"
    }
    
    # 配置告警规则
    configure_alert_rules() {
        echo "配置告警规则"
        
        cat > /tmp/custom-alerts.yaml << 'EOF'
apiVersion: monitoring.coreos.com/v1
kind: PrometheusRule
metadata:
  name: kubernetes-cluster-alerts
  namespace: monitoring
  labels:
    app: kube-prometheus-stack
    release: prometheus-stack
spec:
  groups:
  - name: kubernetes.cluster
    rules:
    - alert: KubernetesNodeReady
      expr: kube_node_status_condition{condition="Ready",status="true"} == 0
      for: 5m
      labels:
        severity: critical
      annotations:
        summary: "Kubernetes节点未就绪"
        description: "节点 {{ $labels.node }} 已经未就绪超过5分钟"
    
    - alert: KubernetesPodCrashLooping
      expr: rate(kube_pod_container_status_restarts_total[15m]) > 0
      for: 5m
      labels:
        severity: warning
      annotations:
        summary: "Pod重启循环"
        description: "Pod {{ $labels.namespace }}/{{ $labels.pod }} 在过去15分钟内重启了 {{ $value }} 次"
    
    - alert: KubernetesMemoryPressure
      expr: kube_node_status_condition{condition="MemoryPressure",status="true"} == 1
      for: 2m
      labels:
        severity: critical
      annotations:
        summary: "节点内存压力"
        description: "节点 {{ $labels.node }} 出现内存压力"
    
    - alert: KubernetesDiskPressure
      expr: kube_node_status_condition{condition="DiskPressure",status="true"} == 1
      for: 2m
      labels:
        severity: critical
      annotations:
        summary: "节点磁盘压力"
        description: "节点 {{ $labels.node }} 出现磁盘压力"
    
    - alert: KubernetesAPIServerDown
      expr: up{job="apiserver"} == 0
      for: 5m
      labels:
        severity: critical
      annotations:
        summary: "Kubernetes API Server宕机"
        description: "Kubernetes API Server已经宕机超过5分钟"
EOF
        
        kubectl apply -f /tmp/custom-alerts.yaml
        
        echo "告警规则配置完成"
    }
    
    create_monitoring_namespace
    deploy_prometheus_operator
    configure_service_monitors
    configure_alert_rules
}

# 配置日志收集
setup_logging() {
    echo "配置日志收集系统，记录一切"
    
    # 部署ELK栈
    deploy_elk_stack() {
        echo "部署ELK日志栈"
        
        # 创建日志命名空间
        kubectl create namespace logging --dry-run=client -o yaml | kubectl apply -f -
        
        # 部署Elasticsearch
        cat > /tmp/elasticsearch.yaml << 'EOF'
apiVersion: apps/v1
kind: StatefulSet
metadata:
  name: elasticsearch
  namespace: logging
spec:
  serviceName: elasticsearch
  replicas: 3
  selector:
    matchLabels:
      app: elasticsearch
  template:
    metadata:
      labels:
        app: elasticsearch
    spec:
      containers:
      - name: elasticsearch
        image: docker.elastic.co/elasticsearch/elasticsearch:7.17.0
        env:
        - name: cluster.name
          value: "kubernetes-logs"
        - name: node.name
          valueFrom:
            fieldRef:
              fieldPath: metadata.name
        - name: discovery.seed_hosts
          value: "elasticsearch-0.elasticsearch.logging.svc.cluster.local,elasticsearch-1.elasticsearch.logging.svc.cluster.local,elasticsearch-2.elasticsearch.logging.svc.cluster.local"
        - name: cluster.initial_master_nodes
          value: "elasticsearch-0,elasticsearch-1,elasticsearch-2"
        - name: ES_JAVA_OPTS
          value: "-Xms2g -Xmx2g"
        - name: xpack.security.enabled
          value: "false"
        ports:
        - containerPort: 9200
          name: http
        - containerPort: 9300
          name: transport
        volumeMounts:
        - name: elasticsearch-data
          mountPath: /usr/share/elasticsearch/data
        resources:
          requests:
            memory: 4Gi
            cpu: 1000m
          limits:
            memory: 6Gi
            cpu: 2000m
  volumeClaimTemplates:
  - metadata:
      name: elasticsearch-data
    spec:
      accessModes: [ "ReadWriteOnce" ]
      storageClassName: fast-ssd
      resources:
        requests:
          storage: 100Gi
---
apiVersion: v1
kind: Service
metadata:
  name: elasticsearch
  namespace: logging
spec:
  clusterIP: None
  selector:
    app: elasticsearch
  ports:
  - port: 9200
    name: http
  - port: 9300
    name: transport
EOF
        
        kubectl apply -f /tmp/elasticsearch.yaml
        
        echo "Elasticsearch部署完成"
    }
    
    # 部署Fluentd DaemonSet
    deploy_fluentd() {
        echo "部署Fluentd日志收集器"
        
        cat > /tmp/fluentd-daemonset.yaml << 'EOF'
apiVersion: apps/v1
kind: DaemonSet
metadata:
  name: fluentd
  namespace: logging
  labels:
    app: fluentd
spec:
  selector:
    matchLabels:
      app: fluentd
  template:
    metadata:
      labels:
        app: fluentd
    spec:
      serviceAccountName: fluentd
      tolerations:
      - key: node-role.kubernetes.io/master
        effect: NoSchedule
      containers:
      - name: fluentd
        image: fluent/fluentd-kubernetes-daemonset:v1-debian-elasticsearch
        env:
        - name: FLUENT_ELASTICSEARCH_HOST
          value: "elasticsearch.logging.svc.cluster.local"
        - name: FLUENT_ELASTICSEARCH_PORT
          value: "9200"
        - name: FLUENT_ELASTICSEARCH_SCHEME
          value: "http"
        - name: FLUENTD_SYSTEMD_CONF
          value: disable
        resources:
          limits:
            memory: 512Mi
            cpu: 500m
          requests:
            memory: 256Mi
            cpu: 100m
        volumeMounts:
        - name: varlog
          mountPath: /var/log
        - name: varlibdockercontainers
          mountPath: /var/lib/docker/containers
          readOnly: true
        - name: fluentd-config
          mountPath: /fluentd/etc
      volumes:
      - name: varlog
        hostPath:
          path: /var/log
      - name: varlibdockercontainers
        hostPath:
          path: /var/lib/docker/containers
      - name: fluentd-config
        configMap:
          name: fluentd-config
---
apiVersion: v1
kind: ServiceAccount
metadata:
  name: fluentd
  namespace: logging
---
apiVersion: rbac.authorization.k8s.io/v1
kind: ClusterRole
metadata:
  name: fluentd
rules:
- apiGroups: [""]
  resources: ["pods", "namespaces"]
  verbs: ["get", "list", "watch"]
---
apiVersion: rbac.authorization.k8s.io/v1
kind: ClusterRoleBinding
metadata:
  name: fluentd
roleRef:
  kind: ClusterRole
  name: fluentd
  apiGroup: rbac.authorization.k8s.io
subjects:
- kind: ServiceAccount
  name: fluentd
  namespace: logging
EOF
        
        kubectl apply -f /tmp/fluentd-daemonset.yaml
        
        echo "Fluentd部署完成"
    }
    
    deploy_elk_stack
    deploy_fluentd
}

# 主函数
main() {
    case "$1" in
        "monitoring")
            deploy_monitoring_stack
            ;;
        "logging")
            setup_logging
            ;;
        "all")
            deploy_monitoring_stack
            setup_logging
            ;;
        *)
            echo "用法: $0 {monitoring|logging|all}"
            echo "monitoring: 部署监控栈"
            echo "logging: 部署日志栈"
            echo "all: 部署完整监控和日志系统"
            ;;
    esac
}

main "$@"
```

---

> 这Kubernetes就像相声界的大班主，管着台上台下所有的演员。掌握了K8s，您就是容器编排界的导演，让千军万马都听您指挥！
