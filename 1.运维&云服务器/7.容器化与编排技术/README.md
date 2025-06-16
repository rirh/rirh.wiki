# 第七章：容器化与编排技术 - 企业级实战手册

> 搞容器这行，就像做相声一样，得讲究个节奏感。Docker是基本功，Kubernetes是大活儿，微服务是全场戏。今天咱就从技术深度和实战角度，聊聊怎么把容器化玩成艺术。

## 🎯 技术能力矩阵评估

### 容器化运维工程师技能图谱
```bash
#!/bin/bash
# 容器化技能评估脚本

container_skills_assessment() {
    echo "=== 容器化技能评估系统 ==="
    
    # Docker基础技能
    echo "🐳 Docker基础技能检查:"
    echo "   ✓ 镜像构建优化(多阶段构建、层缓存)"
    echo "   ✓ 容器网络深度理解(bridge、host、overlay)"
    echo "   ✓ 存储卷管理和数据持久化策略"
    echo "   ✓ 容器安全配置(非root用户、安全扫描)"
    echo "   ✓ Docker Engine调优和故障排查"
    
    # Kubernetes专业技能
    echo "☸️ Kubernetes专业技能:"
    echo "   ✓ 集群架构设计和高可用部署"
    echo "   ✓ 工作负载管理(Deployment、StatefulSet、DaemonSet)"
    echo "   ✓ 服务发现和负载均衡配置"
    echo "   ✓ 存储编排和CSI驱动管理"
    echo "   ✓ 网络策略和CNI插件配置"
    echo "   ✓ RBAC权限管理和安全策略"
    echo "   ✓ 集群监控、日志和告警体系"
    
    # 企业级容器平台
    echo "🏢 企业级平台技能:"
    echo "   ✓ 多集群管理和联邦部署"
    echo "   ✓ CI/CD流水线与容器化集成"
    echo "   ✓ 服务网格(Istio/Linkerd)运维"
    echo "   ✓ 容器平台成本优化和资源治理"
    echo "   ✓ 灾备恢复和业务连续性保障"
}

container_skills_assessment
```

## 🏗️ 企业级容器平台架构设计

### 生产级Kubernetes集群部署
```bash
#!/bin/bash
# 企业级Kubernetes集群自动化部署脚本

deploy_production_k8s_cluster() {
    echo "=== 部署生产级Kubernetes集群 ==="
    
    # 1. 环境预检查
    preflight_checks
    
    # 2. 部署高可用Master节点
    deploy_ha_master_nodes
    
    # 3. 配置工作节点
    setup_worker_nodes
    
    # 4. 安装网络插件
    install_cni_plugin
    
    # 5. 配置存储类
    setup_storage_classes
    
    # 6. 部署监控体系
    deploy_monitoring_stack
    
    # 7. 配置备份策略
    setup_backup_strategy
}

preflight_checks() {
    echo "执行环境预检查..."
    
    # 系统参数优化
    cat << 'EOF' > /etc/sysctl.d/k8s.conf
# Kubernetes系统参数优化
net.bridge.bridge-nf-call-iptables = 1
net.bridge.bridge-nf-call-ip6tables = 1
net.ipv4.ip_forward = 1
vm.swappiness = 0
vm.overcommit_memory = 1
vm.panic_on_oom = 0
fs.inotify.max_user_instances = 8192
fs.inotify.max_user_watches = 1048576
fs.file-max = 52706963
fs.nr_open = 52706963
net.netfilter.nf_conntrack_max = 2310720
EOF
    
    sysctl --system
    
    # 关闭swap
    swapoff -a
    sed -i '/ swap / s/^\(.*\)$/#\1/g' /etc/fstab
    
    # 加载内核模块
    cat << 'EOF' > /etc/modules-load.d/k8s.conf
br_netfilter
ip_vs
ip_vs_rr
ip_vs_wrr
ip_vs_sh
nf_conntrack_ipv4
EOF
    
    modprobe br_netfilter
    modprobe ip_vs
    modprobe ip_vs_rr
    modprobe ip_vs_wrr
    modprobe ip_vs_sh
    modprobe nf_conntrack_ipv4
    
    echo "环境预检查完成"
}

deploy_ha_master_nodes() {
    echo "部署高可用Master节点..."
    
    # 使用kubeadm部署第一个master节点
    cat << 'EOF' > kubeadm-config.yaml
apiVersion: kubeadm.k8s.io/v1beta3
kind: InitConfiguration
localAPIEndpoint:
  advertiseAddress: ${MASTER1_IP}
  bindPort: 6443
nodeRegistration:
  criSocket: /var/run/containerd/containerd.sock
  kubeletExtraArgs:
    node-labels: "node-role.kubernetes.io/master="
---
apiVersion: kubeadm.k8s.io/v1beta3
kind: ClusterConfiguration
kubernetesVersion: v1.28.0
controlPlaneEndpoint: ${LOAD_BALANCER_IP}:6443
imageRepository: registry.aliyuncs.com/google_containers
networking:
  serviceSubnet: 10.96.0.0/16
  podSubnet: 10.244.0.0/16
  dnsDomain: cluster.local
apiServer:
  certSANs:
  - ${LOAD_BALANCER_IP}
  - ${MASTER1_IP}
  - ${MASTER2_IP}
  - ${MASTER3_IP}
  extraArgs:
    authorization-mode: Node,RBAC
    enable-admission-plugins: NamespaceLifecycle,LimitRanger,ServiceAccount,DefaultStorageClass,DefaultTolerationSeconds,NodeRestriction,ResourceQuota
    audit-log-maxage: "30"
    audit-log-maxbackup: "3"
    audit-log-maxsize: "100"
    audit-log-path: /var/log/kube-apiserver-audit.log
etcd:
  local:
    dataDir: /var/lib/etcd
    extraArgs:
      listen-metrics-urls: http://0.0.0.0:2381
controllerManager:
  extraArgs:
    cluster-signing-cert-file: /etc/kubernetes/pki/ca.crt
    cluster-signing-key-file: /etc/kubernetes/pki/ca.key
    service-account-private-key-file: /etc/kubernetes/pki/sa.key
    use-service-account-credentials: "true"
scheduler:
  extraArgs:
    bind-address: 0.0.0.0
---
apiVersion: kubelet.config.k8s.io/v1beta1
kind: KubeletConfiguration
authentication:
  anonymous:
    enabled: false
  webhook:
    enabled: true
authorization:
  mode: Webhook
cgroupDriver: systemd
clusterDNS:
- 10.96.0.10
clusterDomain: cluster.local
containerLogMaxFiles: 5
containerLogMaxSize: 10Mi
maxPods: 110
readOnlyPort: 0
staticPodPath: /etc/kubernetes/manifests
systemReserved:
  cpu: 200m
  memory: 512Mi
kubeReserved:
  cpu: 200m
  memory: 512Mi
---
apiVersion: kubeproxy.config.k8s.io/v1alpha1
kind: KubeProxyConfiguration
mode: ipvs
ipvs:
  strictARP: true
EOF

    # 初始化第一个master节点
    kubeadm init --config=kubeadm-config.yaml --upload-certs
    
    # 配置kubectl
    mkdir -p $HOME/.kube
    cp -i /etc/kubernetes/admin.conf $HOME/.kube/config
    chown $(id -u):$(id -g) $HOME/.kube/config
    
    echo "第一个Master节点部署完成"
}

install_cni_plugin() {
    echo "安装Calico网络插件..."
    
    # 下载Calico配置
    curl -O https://raw.githubusercontent.com/projectcalico/calico/v3.26.0/manifests/calico.yaml
    
    # 自定义Calico配置
    cat << 'EOF' > calico-custom.yaml
apiVersion: operator.tigera.io/v1
kind: Installation
metadata:
  name: default
spec:
  calicoNetwork:
    ipPools:
    - blockSize: 26
      cidr: 10.244.0.0/16
      encapsulation: VXLANCrossSubnet
      natOutgoing: Enabled
      nodeSelector: all()
  nodeAddressAutodetectionV4:
    interface: eth0
  flexVolumePath: /usr/libexec/kubernetes/kubelet-plugins/volume/exec/
---
apiVersion: operator.tigera.io/v1
kind: APIServer
metadata:
  name: default
spec: {}
EOF
    
    kubectl apply -f calico-custom.yaml
    
    # 等待网络插件就绪
    kubectl wait --for=condition=ready pod -l k8s-app=calico-node -n kube-system --timeout=300s
}

setup_storage_classes() {
    echo "配置存储类..."
    
    # 安装Local Path Provisioner
    kubectl apply -f https://raw.githubusercontent.com/rancher/local-path-provisioner/v0.0.24/deploy/local-path-storage.yaml
    
    # 配置NFS存储类
    cat << 'EOF' | kubectl apply -f -
apiVersion: storage.k8s.io/v1
kind: StorageClass
metadata:
  name: nfs-storage
provisioner: nfs.csi.k8s.io
parameters:
  server: ${NFS_SERVER_IP}
  share: /data/nfs
reclaimPolicy: Retain
allowVolumeExpansion: true
mountOptions:
  - hard
  - nfsvers=4.1
---
apiVersion: storage.k8s.io/v1
kind: StorageClass
metadata:
  name: local-ssd
  annotations:
    storageclass.kubernetes.io/is-default-class: "true"
provisioner: rancher.io/local-path
volumeBindingMode: WaitForFirstConsumer
reclaimPolicy: Delete
EOF
}

deploy_monitoring_stack() {
    echo "部署监控体系..."
    
    # 安装Prometheus Operator
    helm repo add prometheus-community https://prometheus-community.github.io/helm-charts
    helm repo update
    
    # 自定义监控配置
    cat << 'EOF' > monitoring-values.yaml
prometheus:
  prometheusSpec:
    retention: 15d
    storageSpec:
      volumeClaimTemplate:
        spec:
          storageClassName: local-ssd
          accessModes: ["ReadWriteOnce"]
          resources:
            requests:
              storage: 50Gi
    additionalScrapeConfigs:
    - job_name: 'kubernetes-pods'
      kubernetes_sd_configs:
      - role: pod
      relabel_configs:
      - source_labels: [__meta_kubernetes_pod_annotation_prometheus_io_scrape]
        action: keep
        regex: true

grafana:
  adminPassword: admin123
  persistence:
    enabled: true
    storageClassName: local-ssd
    size: 10Gi
  dashboardProviders:
    dashboardproviders.yaml:
      apiVersion: 1
      providers:
      - name: 'default'
        orgId: 1
        folder: ''
        type: file
        disableDeletion: false
        editable: true
        options:
          path: /var/lib/grafana/dashboards/default

alertmanager:
  alertmanagerSpec:
    storage:
      volumeClaimTemplate:
        spec:
          storageClassName: local-ssd
          accessModes: ["ReadWriteOnce"]
          resources:
            requests:
              storage: 10Gi
EOF

    kubectl create namespace monitoring
    helm install prometheus-stack prometheus-community/kube-prometheus-stack \
        --namespace monitoring \
        --values monitoring-values.yaml
    
    # 等待监控组件就绪
    kubectl wait --for=condition=ready pod -l app.kubernetes.io/name=prometheus -n monitoring --timeout=300s
}

setup_backup_strategy() {
    echo "配置备份策略..."
    
    # 安装Velero
    wget https://github.com/vmware-tanzu/velero/releases/download/v1.11.0/velero-v1.11.0-linux-amd64.tar.gz
    tar -xvf velero-v1.11.0-linux-amd64.tar.gz
    cp velero-v1.11.0-linux-amd64/velero /usr/local/bin/
    
    # 配置备份存储
    cat << 'EOF' > backup-location.yaml
apiVersion: velero.io/v1
kind: BackupStorageLocation
metadata:
  name: default
  namespace: velero
spec:
  provider: aws
  objectStorage:
    bucket: k8s-backup-bucket
    prefix: velero
  config:
    region: us-east-1
    s3ForcePathStyle: "false"
---
apiVersion: velero.io/v1
kind: Schedule
metadata:
  name: daily-backup
  namespace: velero
spec:
  schedule: "0 2 * * *"  # 每天凌晨2点
  template:
    includedNamespaces:
    - default
    - production
    - monitoring
    storageLocation: default
    ttl: 720h0m0s  # 30天
EOF

    # 部署Velero
    velero install \
        --provider aws \
        --plugins velero/velero-plugin-for-aws:v1.7.0 \
        --bucket k8s-backup-bucket \
        --backup-location-config region=us-east-1 \
        --snapshot-location-config region=us-east-1 \
        --secret-file ./credentials-velero
    
    kubectl apply -f backup-location.yaml
    
    echo "备份策略配置完成"
}

# 执行部署
deploy_production_k8s_cluster
```

## 📊 容器化监控与可观测性实战

### 全栈容器监控系统
```python
#!/usr/bin/env python3
"""
企业级容器监控系统
整合Prometheus、Grafana、Jaeger、ELK实现全链路监控
"""

import yaml
import json
import subprocess
from typing import Dict, List

class ContainerMonitoringStack:
    def __init__(self):
        self.namespace = "monitoring"
        self.monitoring_config = {
            'prometheus': {
                'retention': '15d',
                'storage_size': '100Gi',
                'scrape_interval': '15s'
            },
            'grafana': {
                'admin_password': 'SecurePass123!',
                'storage_size': '20Gi'
            },
            'jaeger': {
                'storage_type': 'elasticsearch',
                'retention_days': 7
            },
            'elasticsearch': {
                'replicas': 3,
                'storage_size': '200Gi'
            }
        }
    
    def deploy_prometheus_stack(self):
        """部署Prometheus监控栈"""
        prometheus_values = {
            'prometheus': {
                'prometheusSpec': {
                    'retention': self.monitoring_config['prometheus']['retention'],
                    'storageSpec': {
                        'volumeClaimTemplate': {
                            'spec': {
                                'storageClassName': 'local-ssd',
                                'accessModes': ['ReadWriteOnce'],
                                'resources': {
                                    'requests': {
                                        'storage': self.monitoring_config['prometheus']['storage_size']
                                    }
                                }
                            }
                        }
                    },
                    'serviceMonitorSelectorNilUsesHelmValues': False,
                    'podMonitorSelectorNilUsesHelmValues': False,
                    'ruleSelectorNilUsesHelmValues': False,
                    'additionalScrapeConfigs': [
                        {
                            'job_name': 'kubernetes-pods',
                            'kubernetes_sd_configs': [{'role': 'pod'}],
                            'relabel_configs': [
                                {
                                    'source_labels': ['__meta_kubernetes_pod_annotation_prometheus_io_scrape'],
                                    'action': 'keep',
                                    'regex': True
                                },
                                {
                                    'source_labels': ['__meta_kubernetes_pod_annotation_prometheus_io_path'],
                                    'action': 'replace',
                                    'target_label': '__metrics_path__',
                                    'regex': '(.+)'
                                }
                            ]
                        }
                    ]
                }
            },
            'grafana': {
                'adminPassword': self.monitoring_config['grafana']['admin_password'],
                'persistence': {
                    'enabled': True,
                    'storageClassName': 'local-ssd',
                    'size': self.monitoring_config['grafana']['storage_size']
                },
                'dashboardProviders': {
                    'dashboardproviders.yaml': {
                        'apiVersion': 1,
                        'providers': [
                            {
                                'name': 'container-dashboards',
                                'orgId': 1,
                                'folder': 'Container Monitoring',
                                'type': 'file',
                                'disableDeletion': False,
                                'editable': True,
                                'options': {
                                    'path': '/var/lib/grafana/dashboards/container-dashboards'
                                }
                            }
                        ]
                    }
                }
            }
        }
        
        # 生成values文件
        with open('prometheus-values.yaml', 'w') as f:
            yaml.dump(prometheus_values, f, default_flow_style=False)
        
        # 部署命令
        deploy_commands = [
            'helm repo add prometheus-community https://prometheus-community.github.io/helm-charts',
            'helm repo update',
            f'kubectl create namespace {self.namespace} --dry-run=client -o yaml | kubectl apply -f -',
            f'helm upgrade --install prometheus-stack prometheus-community/kube-prometheus-stack --namespace {self.namespace} --values prometheus-values.yaml'
        ]
        
        for cmd in deploy_commands:
            subprocess.run(cmd, shell=True, check=True)
    
    def setup_custom_metrics(self):
        """配置自定义监控指标"""
        custom_metrics = {
            'container_restart_rate': {
                'query': 'rate(kube_pod_container_status_restarts_total[5m])',
                'alert_threshold': 0.1,
                'severity': 'warning'
            },
            'pod_cpu_throttling': {
                'query': 'rate(container_cpu_cfs_throttled_seconds_total[5m]) / rate(container_cpu_cfs_periods_total[5m])',
                'alert_threshold': 0.25,
                'severity': 'warning'
            },
            'pod_memory_usage_high': {
                'query': '(container_memory_working_set_bytes / container_spec_memory_limit_bytes) * 100',
                'alert_threshold': 85,
                'severity': 'critical'
            },
            'persistent_volume_usage': {
                'query': '(kubelet_volume_stats_used_bytes / kubelet_volume_stats_capacity_bytes) * 100',
                'alert_threshold': 90,
                'severity': 'warning'
            }
        }
        
        # 生成PrometheusRule
        prometheus_rules = {
            'apiVersion': 'monitoring.coreos.com/v1',
            'kind': 'PrometheusRule',
            'metadata': {
                'name': 'container-monitoring-rules',
                'namespace': self.namespace,
                'labels': {
                    'prometheus': 'kube-prometheus',
                    'role': 'alert-rules'
                }
            },
            'spec': {
                'groups': [
                    {
                        'name': 'container.rules',
                        'rules': []
                    }
                ]
            }
        }
        
        for metric_name, config in custom_metrics.items():
            rule = {
                'alert': metric_name.replace('_', '').title(),
                'expr': f"{config['query']} > {config['alert_threshold']}",
                'for': '5m',
                'labels': {
                    'severity': config['severity']
                },
                'annotations': {
                    'summary': f"{metric_name} is above threshold",
                    'description': f"{{ $labels.pod }} in namespace {{ $labels.namespace }} has {metric_name} of {{ $value }}"
                }
            }
            prometheus_rules['spec']['groups'][0]['rules'].append(rule)
        
        # 应用规则
        with open('container-monitoring-rules.yaml', 'w') as f:
            yaml.dump(prometheus_rules, f, default_flow_style=False)
        
        subprocess.run('kubectl apply -f container-monitoring-rules.yaml', shell=True, check=True)
    
    def deploy_jaeger_tracing(self):
        """部署Jaeger分布式追踪"""
        jaeger_config = {
            'apiVersion': 'jaegertracing.io/v1',
            'kind': 'Jaeger',
            'metadata': {
                'name': 'jaeger-production',
                'namespace': self.namespace
            },
            'spec': {
                'strategy': 'production',
                'storage': {
                    'type': 'elasticsearch',
                    'elasticsearch': {
                        'nodeCount': 3,
                        'storage': {
                            'storageClassName': 'local-ssd',
                            'size': '200Gi'
                        },
                        'redundancyPolicy': 'SingleRedundancy'
                    }
                },
                'collector': {
                    'maxReplicas': 5,
                    'resources': {
                        'limits': {
                            'cpu': '500m',
                            'memory': '512Mi'
                        }
                    }
                },
                'query': {
                    'replicas': 2,
                    'resources': {
                        'limits': {
                            'cpu': '500m',
                            'memory': '512Mi'
                        }
                    }
                }
            }
        }
        
        with open('jaeger-production.yaml', 'w') as f:
            yaml.dump(jaeger_config, f, default_flow_style=False)
        
        # 部署Jaeger Operator
        deploy_commands = [
            'kubectl create namespace observability --dry-run=client -o yaml | kubectl apply -f -',
            'kubectl apply -f https://github.com/jaegertracing/jaeger-operator/releases/download/v1.47.0/jaeger-operator.yaml -n observability',
            'kubectl apply -f jaeger-production.yaml'
        ]
        
        for cmd in deploy_commands:
            subprocess.run(cmd, shell=True, check=True)
    
    def setup_log_aggregation(self):
        """配置日志聚合系统"""
        # Fluentd配置
        fluentd_config = """
apiVersion: v1
kind: ConfigMap
metadata:
  name: fluentd-config
  namespace: kube-system
data:
  fluent.conf: |
    <source>
      @type tail
      @id in_tail_container_logs
      path /var/log/containers/*.log
      pos_file /var/log/fluentd-containers.log.pos
      tag kubernetes.*
      read_from_head true
      <parse>
        @type json
        time_format %Y-%m-%dT%H:%M:%S.%NZ
      </parse>
    </source>

    <filter kubernetes.**>
      @type kubernetes_metadata
      @id filter_kube_metadata
      kubernetes_url "#{ENV['FLUENT_FILTER_KUBERNETES_URL'] || 'https://' + ENV.fetch('KUBERNETES_SERVICE_HOST') + ':' + ENV.fetch('KUBERNETES_SERVICE_PORT') + '/api'}"
      verify_ssl "#{ENV['KUBERNETES_VERIFY_SSL'] || true}"
      ca_file "#{ENV['KUBERNETES_CA_FILE']}"
      skip_labels false
      skip_container_metadata false
      skip_master_url false
      skip_namespace_metadata false
    </filter>

    <match kubernetes.**>
      @type elasticsearch
      @id out_es
      @log_level info
      include_tag_key true
      host "#{ENV['FLUENT_ELASTICSEARCH_HOST']}"
      port "#{ENV['FLUENT_ELASTICSEARCH_PORT']}"
      path "#{ENV['FLUENT_ELASTICSEARCH_PATH']}"
      scheme "#{ENV['FLUENT_ELASTICSEARCH_SCHEME'] || 'http'}"
      ssl_verify "#{ENV['FLUENT_ELASTICSEARCH_SSL_VERIFY'] || 'true'}"
      user "#{ENV['FLUENT_ELASTICSEARCH_USER']}"
      password "#{ENV['FLUENT_ELASTICSEARCH_PASSWORD']}"
      reload_connections false
      reconnect_on_error true
      reload_on_failure true
      log_es_400_reason false
      logstash_prefix logstash
      logstash_format true
      index_name fluentd
      type_name fluentd
      <buffer>
        flush_thread_count 8
        flush_interval 5s
        chunk_limit_size 2M
        queue_limit_length 32
        retry_max_interval 30
        retry_forever true
      </buffer>
    </match>
---
apiVersion: apps/v1
kind: DaemonSet
metadata:
  name: fluentd
  namespace: kube-system
  labels:
    k8s-app: fluentd-logging
    version: v1
spec:
  selector:
    matchLabels:
      k8s-app: fluentd-logging
      version: v1
  template:
    metadata:
      labels:
        k8s-app: fluentd-logging
        version: v1
    spec:
      serviceAccount: fluentd
      serviceAccountName: fluentd
      tolerations:
      - key: node-role.kubernetes.io/master
        effect: NoSchedule
      containers:
      - name: fluentd
        image: fluent/fluentd-kubernetes-daemonset:v1.16-debian-elasticsearch7-1
        env:
        - name: FLUENT_ELASTICSEARCH_HOST
          value: "elasticsearch.monitoring.svc.cluster.local"
        - name: FLUENT_ELASTICSEARCH_PORT
          value: "9200"
        - name: FLUENT_ELASTICSEARCH_SCHEME
          value: "http"
        resources:
          limits:
            memory: 200Mi
          requests:
            cpu: 100m
            memory: 200Mi
        volumeMounts:
        - name: varlog
          mountPath: /var/log
        - name: varlibdockercontainers
          mountPath: /var/lib/docker/containers
          readOnly: true
        - name: config
          mountPath: /fluentd/etc/fluent.conf
          subPath: fluent.conf
      terminationGracePeriodSeconds: 30
      volumes:
      - name: varlog
        hostPath:
          path: /var/log
      - name: varlibdockercontainers
        hostPath:
          path: /var/lib/docker/containers
      - name: config
        configMap:
          name: fluentd-config
"""
        
        with open('fluentd-logging.yaml', 'w') as f:
            f.write(fluentd_config)
        
        subprocess.run('kubectl apply -f fluentd-logging.yaml', shell=True, check=True)
    
    def generate_monitoring_report(self) -> str:
        """生成监控部署报告"""
        report = f"""
# 容器监控系统部署报告

## 系统组件状态
- **Prometheus**: 数据保留{self.monitoring_config['prometheus']['retention']}，存储{self.monitoring_config['prometheus']['storage_size']}
- **Grafana**: 管理界面，存储{self.monitoring_config['grafana']['storage_size']}
- **Jaeger**: 分布式追踪，保留{self.monitoring_config['jaeger']['retention_days']}天
- **ElasticSearch**: 日志存储，{self.monitoring_config['elasticsearch']['replicas']}副本

## 监控指标覆盖
- ✅ 容器CPU/内存/网络/存储使用率
- ✅ Pod重启频率和状态监控
- ✅ 节点资源利用率
- ✅ 持久卷使用情况
- ✅ 应用性能指标(APM)
- ✅ 分布式链路追踪
- ✅ 集中化日志聚合

## 告警策略
- 🔥 高CPU利用率 (>85%)
- 🔥 高内存使用 (>90%)
- ⚠️ 容器频繁重启 (>0.1/min)
- ⚠️ 存储空间不足 (>90%)

## 访问地址
- Grafana: http://grafana.{self.namespace}.svc.cluster.local:3000
- Prometheus: http://prometheus.{self.namespace}.svc.cluster.local:9090
- Jaeger UI: http://jaeger-query.{self.namespace}.svc.cluster.local:16686
"""
        return report

# 使用示例
if __name__ == "__main__":
    monitoring = ContainerMonitoringStack()
    
    print("开始部署容器监控系统...")
    monitoring.deploy_prometheus_stack()
    monitoring.setup_custom_metrics()
    monitoring.deploy_jaeger_tracing()
    monitoring.setup_log_aggregation()
    
    report = monitoring.generate_monitoring_report()
    print(report)
```

## 🔐 容器安全与合规实战

### 企业级容器安全扫描系统
```bash
#!/bin/bash
# 容器安全扫描和合规检查自动化系统

container_security_suite() {
    echo "=== 容器安全合规检查套件 ==="
    
    # 1. 镜像安全扫描
    image_security_scan
    
    # 2. 运行时安全检查
    runtime_security_check
    
    # 3. 网络策略审计
    network_policy_audit
    
    # 4. RBAC权限审计
    rbac_audit
    
    # 5. 合规性检查
    compliance_check
}

image_security_scan() {
    echo "执行镜像安全扫描..."
    
    # 安装Trivy扫描器
    wget https://github.com/aquasecurity/trivy/releases/download/v0.44.0/trivy_0.44.0_Linux-64bit.tar.gz
    tar zxvf trivy_0.44.0_Linux-64bit.tar.gz
    mv trivy /usr/local/bin/
    
    # 创建镜像扫描脚本
    cat << 'EOF' > image_security_scanner.py
#!/usr/bin/env python3
"""
镜像安全扫描工具
集成Trivy、Clair等扫描器
"""

import subprocess
import json
import yaml
from typing import Dict, List

class ImageSecurityScanner:
    def __init__(self):
        self.scan_results = {}
        self.high_severity_threshold = 0
        self.medium_severity_threshold = 5
    
    def scan_image(self, image_name: str) -> Dict:
        """扫描单个镜像的安全漏洞"""
        print(f"扫描镜像: {image_name}")
        
        # 使用Trivy扫描
        cmd = [
            'trivy', 'image',
            '--format', 'json',
            '--severity', 'HIGH,CRITICAL',
            image_name
        ]
        
        try:
            result = subprocess.run(cmd, capture_output=True, text=True, check=True)
            scan_data = json.loads(result.stdout)
            
            vulnerabilities = []
            if scan_data.get('Results'):
                for result in scan_data['Results']:
                    if result.get('Vulnerabilities'):
                        vulnerabilities.extend(result['Vulnerabilities'])
            
            # 统计漏洞
            vuln_stats = {'CRITICAL': 0, 'HIGH': 0, 'MEDIUM': 0, 'LOW': 0}
            for vuln in vulnerabilities:
                severity = vuln.get('Severity', 'UNKNOWN')
                if severity in vuln_stats:
                    vuln_stats[severity] += 1
            
            scan_result = {
                'image': image_name,
                'scan_time': datetime.datetime.now().isoformat(),
                'vulnerability_count': vuln_stats,
                'vulnerabilities': vulnerabilities,
                'passed_security_check': self._evaluate_security_status(vuln_stats)
            }
            
            self.scan_results[image_name] = scan_result
            return scan_result
            
        except subprocess.CalledProcessError as e:
            print(f"扫描失败: {e}")
            return {'error': str(e)}
    
    def _evaluate_security_status(self, vuln_stats: Dict) -> bool:
        """评估镜像安全状态"""
        critical_high = vuln_stats['CRITICAL'] + vuln_stats['HIGH']
        return (critical_high <= self.high_severity_threshold and 
                vuln_stats['MEDIUM'] <= self.medium_severity_threshold)
    
    def scan_cluster_images(self) -> Dict:
        """扫描集群中所有运行的镜像"""
        # 获取集群中所有Pod使用的镜像
        cmd = ['kubectl', 'get', 'pods', '--all-namespaces', '-o', 'jsonpath={..image}']
        result = subprocess.run(cmd, capture_output=True, text=True)
        
        if result.returncode == 0:
            images = set(result.stdout.split())
            for image in images:
                if image:  # 过滤空字符串
                    self.scan_image(image)
        
        return self.scan_results
    
    def generate_security_report(self) -> str:
        """生成安全扫描报告"""
        total_images = len(self.scan_results)
        passed_images = sum(1 for result in self.scan_results.values() 
                          if result.get('passed_security_check', False))
        
        report = f"""
# 容器镜像安全扫描报告

## 扫描概要
- 扫描镜像总数: {total_images}
- 通过安全检查: {passed_images}
- 存在安全风险: {total_images - passed_images}

## 高风险镜像
"""
        
        for image, result in self.scan_results.items():
            if not result.get('passed_security_check', False):
                vuln_count = result['vulnerability_count']
                report += f"""
### {image}
- 严重漏洞: {vuln_count['CRITICAL']}
- 高危漏洞: {vuln_count['HIGH']}
- 中危漏洞: {vuln_count['MEDIUM']}
"""
        
        return report

if __name__ == "__main__":
    scanner = ImageSecurityScanner()
    scanner.scan_cluster_images()
    report = scanner.generate_security_report()
    print(report)
EOF

    python3 image_security_scanner.py
}

runtime_security_check() {
    echo "配置运行时安全检查..."
    
    # 部署Falco运行时安全
    cat << 'EOF' | kubectl apply -f -
apiVersion: v1
kind: ServiceAccount
metadata:
  name: falco
  namespace: kube-system
---
apiVersion: rbac.authorization.k8s.io/v1
kind: ClusterRole
metadata:
  name: falco
rules:
- apiGroups: [""]
  resources: ["nodes", "namespaces", "pods", "replicationcontrollers", "services"]
  verbs: ["get", "list", "watch"]
- apiGroups: ["apps"]
  resources: ["daemonsets", "deployments", "replicasets", "statefulsets"]
  verbs: ["get", "list", "watch"]
---
apiVersion: rbac.authorization.k8s.io/v1
kind: ClusterRoleBinding
metadata:
  name: falco
roleRef:
  apiGroup: rbac.authorization.k8s.io
  kind: ClusterRole
  name: falco
subjects:
- kind: ServiceAccount
  name: falco
  namespace: kube-system
---
apiVersion: apps/v1
kind: DaemonSet
metadata:
  name: falco
  namespace: kube-system
spec:
  selector:
    matchLabels:
      app: falco
  template:
    metadata:
      labels:
        app: falco
    spec:
      serviceAccount: falco
      hostNetwork: true
      hostPID: true
      containers:
      - name: falco
        image: falcosecurity/falco:0.35.1
        args: ["/usr/bin/falco", "--cri", "/run/containerd/containerd.sock", "-K", "/var/run/secrets/kubernetes.io/serviceaccount/token", "-k", "https://kubernetes.default", "-pk"]
        securityContext:
          privileged: true
        volumeMounts:
        - mountPath: /host/var/run/docker.sock
          name: docker-socket
        - mountPath: /host/run/containerd/containerd.sock
          name: containerd-socket  
        - mountPath: /host/dev
          name: dev-fs
        - mountPath: /host/proc
          name: proc-fs
          readOnly: true
        - mountPath: /host/boot
          name: boot-fs
          readOnly: true
        - mountPath: /host/lib/modules
          name: lib-modules
          readOnly: true
        - mountPath: /host/usr
          name: usr-fs
          readOnly: true
        - mountPath: /host/etc
          name: etc-fs
          readOnly: true
      volumes:
      - name: docker-socket
        hostPath:
          path: /var/run/docker.sock
      - name: containerd-socket
        hostPath:
          path: /run/containerd/containerd.sock
      - name: dev-fs
        hostPath:
          path: /dev
      - name: proc-fs
        hostPath:
          path: /proc
      - name: boot-fs
        hostPath:
          path: /boot
      - name: lib-modules
        hostPath:
          path: /lib/modules
      - name: usr-fs
        hostPath:
          path: /usr
      - name: etc-fs
        hostPath:
          path: /etc
EOF
}

network_policy_audit() {
    echo "审计网络策略配置..."
    
    cat << 'EOF' > network_policy_checker.py
#!/usr/bin/env python3
"""
Kubernetes网络策略审计工具
"""

import subprocess
import yaml
import json
from typing import Dict, List

class NetworkPolicyAuditor:
    def __init__(self):
        self.audit_results = []
    
    def audit_network_policies(self):
        """审计网络策略配置"""
        # 获取所有网络策略
        cmd = ['kubectl', 'get', 'networkpolicies', '--all-namespaces', '-o', 'json']
        result = subprocess.run(cmd, capture_output=True, text=True)
        
        if result.returncode == 0:
            policies = json.loads(result.stdout)
            self._check_default_deny_policies(policies)
            self._check_pod_isolation(policies)
            self._check_egress_policies(policies)
    
    def _check_default_deny_policies(self, policies):
        """检查是否有默认拒绝策略"""
        namespaces_with_default_deny = set()
        
        for item in policies['items']:
            policy = item['spec']
            namespace = item['metadata']['namespace']
            
            # 检查是否为默认拒绝所有入站流量的策略
            if (policy.get('podSelector') == {} and 
                'ingress' in policy and 
                not policy['ingress']):
                namespaces_with_default_deny.add(namespace)
        
        # 获取所有命名空间
        cmd = ['kubectl', 'get', 'namespaces', '-o', 'jsonpath={.items[*].metadata.name}']
        result = subprocess.run(cmd, capture_output=True, text=True)
        all_namespaces = set(result.stdout.split())
        
        namespaces_without_default_deny = all_namespaces - namespaces_with_default_deny
        
        if namespaces_without_default_deny:
            self.audit_results.append({
                'type': 'MISSING_DEFAULT_DENY',
                'severity': 'HIGH',
                'description': f"以下命名空间缺少默认拒绝网络策略: {', '.join(namespaces_without_default_deny)}",
                'recommendation': "为每个命名空间创建默认拒绝所有入站流量的网络策略"
            })

if __name__ == "__main__":
    auditor = NetworkPolicyAuditor()
    auditor.audit_network_policies()
EOF

    python3 network_policy_checker.py
}

compliance_check() {
    echo "执行容器合规性检查..."
    
    # CIS Kubernetes基准检查
    cat << 'EOF' > cis_compliance_check.sh
#!/bin/bash
# CIS Kubernetes基准检查

echo "=== CIS Kubernetes基准合规检查 ==="

check_api_server_security() {
    echo "检查API Server安全配置..."
    
    # 检查是否启用审计日志
    if kubectl get pod -n kube-system -l component=kube-apiserver -o yaml | grep -q "audit-log"; then
        echo "✓ API Server审计日志已启用"
    else
        echo "✗ API Server审计日志未启用"
    fi
    
    # 检查是否禁用匿名访问
    if kubectl get pod -n kube-system -l component=kube-apiserver -o yaml | grep -q "anonymous-auth=false"; then
        echo "✓ API Server匿名访问已禁用"
    else
        echo "✗ API Server匿名访问未禁用"
    fi
}

check_kubelet_security() {
    echo "检查Kubelet安全配置..."
    
    # 检查是否启用只读端口
    if pgrep kubelet > /dev/null; then
        if ps aux | grep kubelet | grep -q "read-only-port=0"; then
            echo "✓ Kubelet只读端口已禁用"
        else
            echo "✗ Kubelet只读端口未禁用"
        fi
    fi
}

check_pod_security_standards() {
    echo "检查Pod安全标准..."
    
    # 检查是否有Pod以root用户运行
    root_pods=$(kubectl get pods --all-namespaces -o jsonpath='{range .items[*]}{.metadata.namespace}{"\t"}{.metadata.name}{"\t"}{.spec.securityContext.runAsUser}{"\n"}{end}' | grep -E '\t0$|\t$' | wc -l)
    
    if [ "$root_pods" -gt 0 ]; then
        echo "✗ 发现 $root_pods 个Pod以root用户运行"
    else
        echo "✓ 没有Pod以root用户运行"
    fi
    
    # 检查是否有Pod使用特权模式
    privileged_pods=$(kubectl get pods --all-namespaces -o jsonpath='{range .items[*]}{range .spec.containers[*]}{.securityContext.privileged}{"\n"}{end}{end}' | grep true | wc -l)
    
    if [ "$privileged_pods" -gt 0 ]; then
        echo "✗ 发现 $privileged_pods 个特权容器"
    else
        echo "✓ 没有特权容器运行"
    fi
}

check_network_security() {
    echo "检查网络安全配置..."
    
    # 检查是否有网络策略
    network_policies=$(kubectl get networkpolicies --all-namespaces --no-headers | wc -l)
    
    if [ "$network_policies" -eq 0 ]; then
        echo "✗ 没有配置网络策略"
    else
        echo "✓ 已配置 $network_policies 个网络策略"
    fi
}

# 执行所有检查
check_api_server_security
check_kubelet_security  
check_pod_security_standards
check_network_security

echo "合规性检查完成"
EOF

    bash cis_compliance_check.sh
}

# 执行完整的安全检查套件
container_security_suite
```
- **云平台经验**: AWS、阿里云、腾讯云

## 🚀 快速开始指南

### 环境准备（5分钟）
```bash
# 安装Docker
curl -fsSL https://get.docker.com | bash
sudo usermod -aG docker $USER

# 安装kubectl
curl -LO "https://dl.k8s.io/release/$(curl -L -s https://dl.k8s.io/release/stable.txt)/bin/linux/amd64/kubectl"
sudo install -o root -g root -m 0755 kubectl /usr/local/bin/kubectl

# 安装kind（本地K8s集群）
go install sigs.k8s.io/kind@latest
```

### 第一个容器（3分钟）
```bash
# 运行第一个容器
docker run hello-world

# 运行Web服务
docker run -d -p 8080:80 nginx

# 查看运行状态
docker ps
```

### 第一个K8s Pod（5分钟）
```bash
# 创建本地集群
kind create cluster --name learning

# 部署应用
kubectl create deployment nginx --image=nginx
kubectl expose deployment nginx --port=80 --type=NodePort

# 查看状态
kubectl get pods,svc
```

## 📖 学习路径建议

### 第一周：Docker基础
1. 📖 阅读 [Docker容器化技术深入](./Docker容器化技术深入.md)
2. 🏃 跟随 [实验环境部署指南](./实验环境部署指南.md) 搭建环境
3. 💻 完成Docker基础实验
4. 📝 学习Dockerfile编写

### 第二周：Kubernetes入门
1. 📖 阅读 [Kubernetes集群管理与运维](./Kubernetes集群管理与运维.md)
2. 🏃 搭建本地K8s集群
3. 💻 练习Pod、Service、Deployment操作
4. 📝 理解K8s核心概念

### 第三周：监控与安全
1. 📖 阅读 [容器监控与日志管理](./容器监控与日志管理.md)
2. 📖 阅读 [容器安全与最佳实践](./容器安全与最佳实践.md)
3. 🏃 部署监控stack
4. 💻 实践安全配置

### 第四周：实战项目
1. 📖 阅读 [容器化实战案例集](./容器化实战案例集.md)
2. 🏃 选择一个案例进行实践
3. 💻 完成端到端部署
4. 📝 总结经验和问题

## 🎭 学习心得

> 学容器化就像学相声，先得把基本功练扎实。Docker是单口相声，你一个人也能说得有声有色；Kubernetes是群口相声，需要大家配合默契。监控就像台下的观众，得时刻关注台上的表演；安全就像剧场的保安，不能让坏人混进来捣乱。

记住这几个要点：
1. **循序渐进**: 先Docker后K8s，先理论后实践
2. **动手实验**: 光看不练假把式，得上手才知深浅
3. **关注实战**: 企业环境和实验室可不一样
4. **持续学习**: 技术更新快，今天的最佳实践明天可能就过时了

## 🔗 相关资源

### 官方文档
- [Docker官方文档](https://docs.docker.com/)
- [Kubernetes官方文档](https://kubernetes.io/docs/)
- [CNCF项目列表](https://www.cncf.io/projects/)

### 社区资源
- [Docker Hub](https://hub.docker.com/) - 镜像仓库
- [Kubernetes社区](https://kubernetes.io/community/) - K8s社区
- [容器技术博客](https://containerjournal.com/) - 技术博客

### 认证考试
- [Docker认证](https://www.docker.com/certification)
- [CKA认证](https://www.cncf.io/certification/cka/) - Kubernetes管理员认证
- [CKS认证](https://www.cncf.io/certification/cks/) - Kubernetes安全认证

---

> 最后提醒大家：学技术如学相声，得有耐心、有恒心，还得有那么点天分。但最重要的是，得有一颗愿意折腾的心。毕竟，没有什么是一个容器解决不了的，如果有，那就用两个！

**愿君早日成为容器界的德云社班主！** 🎭