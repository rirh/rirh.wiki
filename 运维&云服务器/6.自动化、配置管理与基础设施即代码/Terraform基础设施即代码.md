# Terraform基础设施即代码

> 话说这Terraform啊，就像相声里的垫话，看似可有可无，实则是整场演出的灵魂。今天咱就聊聊怎么用Terraform把基础设施管理得井井有条，就像台上台下都明明白白。

## 基础概念与安装

### Terraform是什么？
Terraform就是个"基础设施即代码"的工具，把服务器、网络、存储都用代码管理起来，就像把相声段子都写成剧本一样规范。

```bash
#!/bin/bash
# Terraform安装脚本 - 一键安装，省心省力

# 检测系统架构
detect_arch() {
    local arch=$(uname -m)
    case $arch in
        x86_64)
            echo "amd64"
            ;;
        aarch64|arm64)
            echo "arm64"
            ;;
        *)
            echo "兄弟，这架构我还真没见过：$arch"
            exit 1
            ;;
    esac
}

# 获取最新版本
get_latest_version() {
    echo "正在获取最新版本，就像打听最新段子一样"
    curl -s https://api.github.com/repos/hashicorp/terraform/releases/latest | \
        grep '"tag_name"' | \
        sed -E 's/.*"v([^"]+)".*/\1/'
}

# 安装Terraform
install_terraform() {
    local version=${1:-$(get_latest_version)}
    local arch=$(detect_arch)
    local os="linux"
    
    if [[ "$OSTYPE" == "darwin"* ]]; then
        os="darwin"
    fi
    
    echo "开始安装Terraform ${version}，架构：${arch}，系统：${os}"
    
    # 下载地址
    local download_url="https://releases.hashicorp.com/terraform/${version}/terraform_${version}_${os}_${arch}.zip"
    
    # 创建临时目录
    local temp_dir=$(mktemp -d)
    cd "$temp_dir"
    
    # 下载安装包
    echo "下载Terraform安装包..."
    curl -LO "$download_url"
    
    # 解压安装
    unzip "terraform_${version}_${os}_${arch}.zip"
    sudo mv terraform /usr/local/bin/
    
    # 清理临时文件
    cd - > /dev/null
    rm -rf "$temp_dir"
    
    # 验证安装
    if terraform version > /dev/null 2>&1; then
        echo "Terraform安装成功！版本：$(terraform version | head -1)"
    else
        echo "安装失败，这就尴尬了"
        exit 1
    fi
}

# 配置自动补全
setup_completion() {
    echo "配置命令行补全"
    
    # Bash补全
    if [ -n "$BASH_VERSION" ]; then
        terraform -install-autocomplete
        echo "Bash补全配置完成"
    fi
    
    # Zsh补全
    if [ -n "$ZSH_VERSION" ]; then
        terraform -install-autocomplete
        echo "Zsh补全配置完成"
    fi
}

# 创建工作目录结构
setup_workspace() {
    echo "创建Terraform工作空间"
    
    mkdir -p terraform-workspace/{
        environments/{dev,staging,prod},
        modules/{compute,network,storage,security},
        shared/{providers,data,locals},
        scripts
    }
    
    # 创建gitignore
    cat > terraform-workspace/.gitignore << 'EOF'
# Terraform相关文件
*.tfstate
*.tfstate.*
*.tfvars
*.tfplan
.terraform/
.terraform.lock.hcl

# IDE相关
.vscode/
.idea/
*.swp
*.swo

# 系统文件
.DS_Store
Thumbs.db
EOF

    # 创建README
    cat > terraform-workspace/README.md << 'EOF'
# Terraform基础设施项目

这个项目就像相声的剧本一样，井井有条。

## 目录结构
- `environments/`: 环境配置（开发、测试、生产）
- `modules/`: 可复用模块
- `shared/`: 共享配置
- `scripts/`: 辅助脚本

## 使用方法
1. 初始化：`terraform init`
2. 规划：`terraform plan`
3. 应用：`terraform apply`
4. 销毁：`terraform destroy`
EOF

    echo "工作空间创建完成，现在就像有了专门的剧场"
}

# 主函数
main() {
    echo "开始安装配置Terraform，就像准备一场精彩演出"
    
    # 检查权限
    if ! sudo -n true 2>/dev/null; then
        echo "需要sudo权限，就像上台需要票一样"
        exit 1
    fi
    
    install_terraform "$1"
    setup_completion
    setup_workspace
    
    echo "Terraform安装配置完成！现在您就是基础设施界的相声大师了"
    echo "工作目录：./terraform-workspace"
    echo "使用 'terraform --help' 查看帮助信息"
}

main "$@"
```

## 基础语法与配置

### Provider配置
就像相声演员要选择合适的剧场一样，Terraform需要配置Provider：

```hcl
# providers.tf - Provider配置
terraform {
  required_version = ">= 1.0"
  
  required_providers {
    # 阿里云 - 国内主流选择
    alicloud = {
      source  = "aliyun/alicloud"
      version = "~> 1.200"
    }
    
    # 腾讯云 - 另一个不错的选择
    tencentcloud = {
      source  = "tencentcloudstack/tencentcloud"
      version = "~> 1.80"
    }
    
    # AWS - 国际标杆
    aws = {
      source  = "hashicorp/aws"
      version = "~> 5.0"
    }
    
    # 随机数生成器 - 就像相声里的随机包袱
    random = {
      source  = "hashicorp/random"
      version = "~> 3.1"
    }
  }
  
  # 状态文件后端配置
  backend "s3" {
    # 可以是阿里云OSS、腾讯云COS等
    bucket         = "terraform-state-bucket"
    key            = "infrastructure/terraform.tfstate"
    region         = "cn-hangzhou"
    encrypt        = true
    dynamodb_table = "terraform-locks"  # 状态锁定
  }
}

# 阿里云Provider配置
provider "alicloud" {
  # 访问密钥通过环境变量设置
  # export ALICLOUD_ACCESS_KEY="your-access-key"
  # export ALICLOUD_SECRET_KEY="your-secret-key"
  region = var.region
  
  # 默认标签，就像演员的艺名标签
  default_tags {
    tags = {
      Environment = var.environment
      Project     = var.project_name
      ManagedBy   = "Terraform"
      Owner       = var.owner
    }
  }
}

# 腾讯云Provider配置  
provider "tencentcloud" {
  # 访问密钥通过环境变量设置
  # export TENCENTCLOUD_SECRET_ID="your-secret-id"
  # export TENCENTCLOUD_SECRET_KEY="your-secret-key"
  region = var.region
}

# AWS Provider配置
provider "aws" {
  # 访问密钥通过环境变量设置
  # export AWS_ACCESS_KEY_ID="your-access-key"
  # export AWS_SECRET_ACCESS_KEY="your-secret-key"
  region = var.region
  
  default_tags {
    tags = {
      Environment = var.environment
      Project     = var.project_name
      ManagedBy   = "Terraform"
    }
  }
}
```

### 变量定义
就像相声的台词本一样，变量要清楚明了：

```hcl
# variables.tf - 变量定义
variable "region" {
  description = "部署区域，就像选择剧场的位置"
  type        = string
  default     = "cn-hangzhou"
  
  validation {
    condition = contains([
      "cn-hangzhou", "cn-shanghai", "cn-beijing", 
      "cn-shenzhen", "cn-qingdao"
    ], var.region)
    error_message = "区域必须是支持的阿里云区域。"
  }
}

variable "environment" {
  description = "环境名称"
  type        = string
  
  validation {
    condition     = contains(["dev", "staging", "prod"], var.environment)
    error_message = "环境必须是 dev、staging 或 prod。"
  }
}

variable "project_name" {
  description = "项目名称，就像相声的名字"
  type        = string
  default     = "my-infrastructure"
}

variable "owner" {
  description = "项目负责人"
  type        = string
  default     = "ops-team"
}

# 复杂变量类型
variable "vpc_config" {
  description = "VPC配置信息"
  type = object({
    cidr_block           = string
    enable_dns_hostnames = bool
    enable_dns_support   = bool
    availability_zones   = list(string)
  })
  
  default = {
    cidr_block           = "10.0.0.0/16"
    enable_dns_hostnames = true
    enable_dns_support   = true
    availability_zones   = ["cn-hangzhou-g", "cn-hangzhou-h"]
  }
}

variable "instance_configs" {
  description = "实例配置列表"
  type = map(object({
    instance_type   = string
    image_id        = string
    security_groups = list(string)
    subnet_id       = string
    key_name        = string
    user_data       = optional(string)
  }))
  
  default = {}
}

# 敏感变量
variable "database_password" {
  description = "数据库密码，要保密的"
  type        = string
  sensitive   = true
}

variable "api_keys" {
  description = "API密钥列表"
  type        = map(string)
  sensitive   = true
  default     = {}
}
```

### 本地值与数据源

```hcl
# locals.tf - 本地值定义
locals {
  # 通用标签，就像统一的舞台布景
  common_tags = {
    Environment = var.environment
    Project     = var.project_name
    ManagedBy   = "Terraform"
    Owner       = var.owner
    CreatedAt   = timestamp()
  }
  
  # 命名约定
  name_prefix = "${var.project_name}-${var.environment}"
  
  # 可用区映射
  az_map = {
    "cn-hangzhou" = ["cn-hangzhou-g", "cn-hangzhou-h", "cn-hangzhou-i"]
    "cn-shanghai" = ["cn-shanghai-a", "cn-shanghai-b", "cn-shanghai-c"]
    "cn-beijing"  = ["cn-beijing-a", "cn-beijing-b", "cn-beijing-c"]
  }
  
  # 实例规格映射
  instance_type_map = {
    "small"  = "ecs.t6-c1m1.large"
    "medium" = "ecs.c6.large"
    "large"  = "ecs.c6.xlarge"
    "xlarge" = "ecs.c6.2xlarge"
  }
  
  # 网络配置
  subnets = {
    public = [
      {
        name       = "public-subnet-1"
        cidr_block = "10.0.1.0/24"
        az         = local.az_map[var.region][0]
      },
      {
        name       = "public-subnet-2"
        cidr_block = "10.0.2.0/24"
        az         = local.az_map[var.region][1]
      }
    ]
    
    private = [
      {
        name       = "private-subnet-1"
        cidr_block = "10.0.11.0/24"
        az         = local.az_map[var.region][0]
      },
      {
        name       = "private-subnet-2"
        cidr_block = "10.0.12.0/24"
        az         = local.az_map[var.region][1]
      }
    ]
  }
}

# data.tf - 数据源定义
# 获取可用区信息
data "alicloud_zones" "available" {
  available_instance_type = "ecs.c6.large"
  available_disk_category = "cloud_essd"
}

# 获取最新的镜像
data "alicloud_images" "ubuntu" {
  name_regex  = "^ubuntu_20_04_x64*"
  most_recent = true
  owners      = "system"
}

data "alicloud_images" "centos" {
  name_regex  = "^centos_8_4_x64*"
  most_recent = true
  owners      = "system"
}

# 获取当前账户信息
data "alicloud_caller_identity" "current" {}

# 获取VPC信息（如果使用现有VPC）
data "alicloud_vpcs" "existing" {
  count      = var.use_existing_vpc ? 1 : 0
  name_regex = var.existing_vpc_name
}
```

## 模块化设计

### 网络模块
就像相声的舞台搭建一样，网络是基础：

```hcl
# modules/network/main.tf
# VPC网络模块 - 搭建舞台

# VPC创建
resource "alicloud_vpc" "main" {
  vpc_name   = "${local.name_prefix}-vpc"
  cidr_block = var.vpc_cidr
  
  tags = merge(local.common_tags, {
    Name = "${local.name_prefix}-vpc"
    Type = "Network"
  })
}

# 公网子网
resource "alicloud_vswitch" "public" {
  count = length(local.subnets.public)
  
  vpc_id       = alicloud_vpc.main.id
  vswitch_name = "${local.name_prefix}-${local.subnets.public[count.index].name}"
  cidr_block   = local.subnets.public[count.index].cidr_block
  zone_id      = local.subnets.public[count.index].az
  
  tags = merge(local.common_tags, {
    Name = "${local.name_prefix}-${local.subnets.public[count.index].name}"
    Type = "Public"
  })
}

# 私有子网
resource "alicloud_vswitch" "private" {
  count = length(local.subnets.private)
  
  vpc_id       = alicloud_vpc.main.id
  vswitch_name = "${local.name_prefix}-${local.subnets.private[count.index].name}"
  cidr_block   = local.subnets.private[count.index].cidr_block
  zone_id      = local.subnets.private[count.index].az
  
  tags = merge(local.common_tags, {
    Name = "${local.name_prefix}-${local.subnets.private[count.index].name}"
    Type = "Private"
  })
}

# NAT网关 - 就像后台通道
resource "alicloud_nat_gateway" "main" {
  count = var.enable_nat_gateway ? 1 : 0
  
  vpc_id               = alicloud_vpc.main.id
  nat_gateway_name     = "${local.name_prefix}-nat"
  payment_type         = "PayAsYouGo"
  vswitch_id           = alicloud_vswitch.public[0].id
  nat_type             = "Enhanced"
  
  tags = merge(local.common_tags, {
    Name = "${local.name_prefix}-nat"
  })
}

# 弹性IP
resource "alicloud_eip_address" "nat" {
  count = var.enable_nat_gateway ? 1 : 0
  
  address_name         = "${local.name_prefix}-nat-eip"
  payment_type         = "PayAsYouGo"
  bandwidth            = var.nat_gateway_bandwidth
  internet_charge_type = "PayByTraffic"
  
  tags = merge(local.common_tags, {
    Name = "${local.name_prefix}-nat-eip"
  })
}

# EIP与NAT网关关联
resource "alicloud_eip_association" "nat" {
  count = var.enable_nat_gateway ? 1 : 0
  
  allocation_id = alicloud_eip_address.nat[0].id
  instance_id   = alicloud_nat_gateway.main[0].id
  instance_type = "Nat"
}

# SNAT规则
resource "alicloud_snat_entry" "private" {
  count = var.enable_nat_gateway ? length(alicloud_vswitch.private) : 0
  
  snat_table_id     = alicloud_nat_gateway.main[0].snat_table_ids
  source_vswitch_id = alicloud_vswitch.private[count.index].id
  snat_ip           = alicloud_eip_address.nat[0].ip_address
}

# 路由表
resource "alicloud_route_table" "private" {
  count = length(alicloud_vswitch.private)
  
  vpc_id           = alicloud_vpc.main.id
  route_table_name = "${local.name_prefix}-private-rt-${count.index + 1}"
  
  tags = merge(local.common_tags, {
    Name = "${local.name_prefix}-private-rt-${count.index + 1}"
  })
}

# 路由表关联
resource "alicloud_route_table_attachment" "private" {
  count = length(alicloud_vswitch.private)
  
  vswitch_id     = alicloud_vswitch.private[count.index].id
  route_table_id = alicloud_route_table.private[count.index].id
}
```

### 安全组模块

```hcl
# modules/security/main.tf
# 安全组模块 - 就像剧场的安保

# Web服务器安全组
resource "alicloud_security_group" "web" {
  name        = "${local.name_prefix}-web-sg"
  description = "Web服务器安全组"
  vpc_id      = var.vpc_id
  
  tags = merge(local.common_tags, {
    Name = "${local.name_prefix}-web-sg"
    Type = "Web"
  })
}

# Web安全组规则
resource "alicloud_security_group_rule" "web_http" {
  type              = "ingress"
  ip_protocol       = "tcp"
  port_range        = "80/80"
  security_group_id = alicloud_security_group.web.id
  cidr_ip           = "0.0.0.0/0"
  description       = "允许HTTP访问"
}

resource "alicloud_security_group_rule" "web_https" {
  type              = "ingress"
  ip_protocol       = "tcp"
  port_range        = "443/443"
  security_group_id = alicloud_security_group.web.id
  cidr_ip           = "0.0.0.0/0"
  description       = "允许HTTPS访问"
}

resource "alicloud_security_group_rule" "web_ssh" {
  type              = "ingress"
  ip_protocol       = "tcp"
  port_range        = "22/22"
  security_group_id = alicloud_security_group.web.id
  cidr_ip           = var.admin_cidr
  description       = "管理员SSH访问"
}

# 数据库安全组
resource "alicloud_security_group" "database" {
  name        = "${local.name_prefix}-db-sg"
  description = "数据库服务器安全组"
  vpc_id      = var.vpc_id
  
  tags = merge(local.common_tags, {
    Name = "${local.name_prefix}-db-sg"
    Type = "Database"
  })
}

# 数据库安全组规则
resource "alicloud_security_group_rule" "db_mysql" {
  type                     = "ingress"
  ip_protocol              = "tcp"
  port_range               = "3306/3306"
  security_group_id        = alicloud_security_group.database.id
  source_security_group_id = alicloud_security_group.web.id
  description              = "允许Web服务器访问MySQL"
}

resource "alicloud_security_group_rule" "db_redis" {
  type                     = "ingress"
  ip_protocol              = "tcp"
  port_range               = "6379/6379"
  security_group_id        = alicloud_security_group.database.id
  source_security_group_id = alicloud_security_group.web.id
  description              = "允许Web服务器访问Redis"
}

# 负载均衡安全组
resource "alicloud_security_group" "loadbalancer" {
  name        = "${local.name_prefix}-lb-sg"
  description = "负载均衡安全组"
  vpc_id      = var.vpc_id
  
  tags = merge(local.common_tags, {
    Name = "${local.name_prefix}-lb-sg"
    Type = "LoadBalancer"
  })
}

# 负载均衡安全组规则
resource "alicloud_security_group_rule" "lb_http" {
  type              = "ingress"
  ip_protocol       = "tcp"
  port_range        = "80/80"
  security_group_id = alicloud_security_group.loadbalancer.id
  cidr_ip           = "0.0.0.0/0"
  description       = "允许公网HTTP访问"
}

resource "alicloud_security_group_rule" "lb_https" {
  type              = "ingress"
  ip_protocol       = "tcp"
  port_range        = "443/443"
  security_group_id = alicloud_security_group.loadbalancer.id
  cidr_ip           = "0.0.0.0/0"
  description       = "允许公网HTTPS访问"
}
```

### 计算模块

```hcl
# modules/compute/main.tf
# 计算模块 - 演员上台表演

# 启动模板
resource "alicloud_ecs_launch_template" "web" {
  name                 = "${local.name_prefix}-web-template"
  description          = "Web服务器启动模板"
  image_id             = var.image_id
  instance_type        = var.instance_type
  security_group_ids   = var.security_group_ids
  key_pair_name        = var.key_pair_name
  
  # 系统盘配置
  system_disk_category = "cloud_essd"
  system_disk_size     = var.system_disk_size
  
  # 数据盘配置
  dynamic "data_disks" {
    for_each = var.data_disks
    content {
      name     = data_disks.value.name
      size     = data_disks.value.size
      category = data_disks.value.category
    }
  }
  
  # 用户数据脚本
  user_data = base64encode(templatefile("${path.module}/scripts/web-init.sh", {
    environment = var.environment
    project     = var.project_name
  }))
  
  tags = merge(local.common_tags, {
    Name = "${local.name_prefix}-web-template"
  })
}

# 自动伸缩组
resource "alicloud_ess_scaling_group" "web" {
  scaling_group_name   = "${local.name_prefix}-web-asg"
  min_size             = var.min_size
  max_size             = var.max_size
  desired_capacity     = var.desired_capacity
  vswitch_ids          = var.subnet_ids
  removal_policies     = ["OldestInstance", "OldestScalingConfiguration"]
  
  tags = merge(local.common_tags, {
    Name = "${local.name_prefix}-web-asg"
  })
}

# 伸缩配置
resource "alicloud_ess_scaling_configuration" "web" {
  scaling_group_id    = alicloud_ess_scaling_group.web.id
  image_id            = var.image_id
  instance_type       = var.instance_type
  security_group_id   = var.security_group_ids[0]
  key_name            = var.key_pair_name
  system_disk_category = "cloud_essd"
  system_disk_size    = var.system_disk_size
  enable              = true
  active              = true
  
  # 用户数据
  user_data = base64encode(templatefile("${path.module}/scripts/web-init.sh", {
    environment = var.environment
    project     = var.project_name
  }))
  
  tags = merge(local.common_tags, {
    Name = "${local.name_prefix}-web-scaling-config"
  })
}

# 伸缩规则
resource "alicloud_ess_scaling_rule" "scale_out" {
  scaling_group_id = alicloud_ess_scaling_group.web.id
  adjustment_type  = "ChangeInCapacity"
  adjustment_value = 1
  cooldown         = 300
  scaling_rule_name = "${local.name_prefix}-scale-out"
}

resource "alicloud_ess_scaling_rule" "scale_in" {
  scaling_group_id = alicloud_ess_scaling_group.web.id
  adjustment_type  = "ChangeInCapacity"
  adjustment_value = -1
  cooldown         = 300
  scaling_rule_name = "${local.name_prefix}-scale-in"
}

# 报警规则
resource "alicloud_cms_alarm" "cpu_high" {
  name         = "${local.name_prefix}-cpu-high"
  project      = "acs_ecs_dashboard"
  metric       = "CPUUtilization"
  dimensions = {
    scaling_group = alicloud_ess_scaling_group.web.id
  }
  statistics      = "Average"
  period          = 300
  operator        = ">="
  threshold       = "80"
  triggered_count = 2
  contact_groups  = [var.alarm_contact_group]
  
  escalations_critical {
    statistics      = "Average"
    comparison_operator = ">="
    threshold       = "80"
    times           = 2
  }
}
```

## 高级特性应用

### 工作空间管理

```bash
#!/bin/bash
# Terraform工作空间管理脚本

# 工作空间操作函数
workspace_operations() {
    echo "Terraform工作空间管理，就像管理不同的演出场次"
    
    case "$1" in
        "create")
            create_workspace "$2"
            ;;
        "select")
            select_workspace "$2"
            ;;
        "list")
            list_workspaces
            ;;
        "delete")
            delete_workspace "$2"
            ;;
        *)
            echo "用法: $0 {create|select|list|delete} [workspace_name]"
            ;;
    esac
}

# 创建工作空间
create_workspace() {
    local workspace_name=$1
    
    if [ -z "$workspace_name" ]; then
        echo "请提供工作空间名称"
        exit 1
    fi
    
    echo "创建工作空间: $workspace_name"
    terraform workspace new "$workspace_name"
    
    # 创建对应的变量文件
    cat > "terraform.${workspace_name}.tfvars" << EOF
# ${workspace_name} 环境变量配置
environment = "${workspace_name}"
region      = "cn-hangzhou"

# 根据环境调整配置
instance_type = $([ "$workspace_name" = "prod" ] && echo '"ecs.c6.xlarge"' || echo '"ecs.c6.large"')
min_size      = $([ "$workspace_name" = "prod" ] && echo '2' || echo '1')
max_size      = $([ "$workspace_name" = "prod" ] && echo '10' || echo '3')
EOF

    echo "工作空间 $workspace_name 创建完成"
}

# 选择工作空间
select_workspace() {
    local workspace_name=$1
    
    if [ -z "$workspace_name" ]; then
        echo "请提供工作空间名称"
        exit 1
    fi
    
    echo "切换到工作空间: $workspace_name"
    terraform workspace select "$workspace_name"
    
    echo "当前工作空间: $(terraform workspace show)"
}

# 列出工作空间
list_workspaces() {
    echo "可用的工作空间:"
    terraform workspace list
}

# 删除工作空间
delete_workspace() {
    local workspace_name=$1
    
    if [ -z "$workspace_name" ]; then
        echo "请提供工作空间名称"
        exit 1
    fi
    
    # 确认删除
    read -p "确定要删除工作空间 $workspace_name 吗？(y/N): " confirm
    if [ "$confirm" != "y" ] && [ "$confirm" != "Y" ]; then
        echo "取消删除操作"
        exit 0
    fi
    
    # 切换到default工作空间
    terraform workspace select default
    
    # 删除工作空间
    terraform workspace delete "$workspace_name"
    
    # 删除对应的变量文件
    rm -f "terraform.${workspace_name}.tfvars"
    
    echo "工作空间 $workspace_name 删除完成"
}

# 主函数
workspace_operations "$@"
```

### 状态管理脚本

```bash
#!/bin/bash
# Terraform状态管理脚本

# 状态文件操作
state_operations() {
    echo "Terraform状态管理，就像管理演出记录"
    
    case "$1" in
        "backup")
            backup_state
            ;;
        "restore")
            restore_state "$2"
            ;;
        "list")
            list_resources
            ;;
        "show")
            show_resource "$2"
            ;;
        "mv")
            move_resource "$2" "$3"
            ;;
        "rm")
            remove_resource "$2"
            ;;
        "import")
            import_resource "$2" "$3"
            ;;
        *)
            echo "用法: $0 {backup|restore|list|show|mv|rm|import} [参数]"
            ;;
    esac
}

# 备份状态文件
backup_state() {
    local timestamp=$(date +%Y%m%d_%H%M%S)
    local workspace=$(terraform workspace show)
    local backup_file="terraform.tfstate.${workspace}.${timestamp}.backup"
    
    echo "备份状态文件到: $backup_file"
    terraform state pull > "$backup_file"
    
    # 压缩备份文件
    gzip "$backup_file"
    
    echo "状态文件备份完成: ${backup_file}.gz"
}

# 恢复状态文件
restore_state() {
    local backup_file=$1
    
    if [ -z "$backup_file" ]; then
        echo "请提供备份文件路径"
        exit 1
    fi
    
    if [ ! -f "$backup_file" ]; then
        echo "备份文件不存在: $backup_file"
        exit 1
    fi
    
    # 确认恢复
    read -p "确定要恢复状态文件吗？这将覆盖当前状态！(y/N): " confirm
    if [ "$confirm" != "y" ] && [ "$confirm" != "Y" ]; then
        echo "取消恢复操作"
        exit 0
    fi
    
    # 解压并恢复
    if [[ "$backup_file" == *.gz ]]; then
        zcat "$backup_file" | terraform state push -
    else
        cat "$backup_file" | terraform state push -
    fi
    
    echo "状态文件恢复完成"
}

# 列出资源
list_resources() {
    echo "当前状态中的资源:"
    terraform state list | sort
}

# 显示资源详情
show_resource() {
    local resource_address=$1
    
    if [ -z "$resource_address" ]; then
        echo "请提供资源地址"
        exit 1
    fi
    
    echo "资源详情: $resource_address"
    terraform state show "$resource_address"
}

# 移动资源
move_resource() {
    local source=$1
    local destination=$2
    
    if [ -z "$source" ] || [ -z "$destination" ]; then
        echo "请提供源地址和目标地址"
        echo "用法: move_resource <source> <destination>"
        exit 1
    fi
    
    echo "移动资源: $source -> $destination"
    terraform state mv "$source" "$destination"
}

# 删除资源
remove_resource() {
    local resource_address=$1
    
    if [ -z "$resource_address" ]; then
        echo "请提供资源地址"
        exit 1
    fi
    
    # 确认删除
    read -p "确定要从状态中删除资源 $resource_address 吗？(y/N): " confirm
    if [ "$confirm" != "y" ] && [ "$confirm" != "Y" ]; then
        echo "取消删除操作"
        exit 0
    fi
    
    echo "从状态中删除资源: $resource_address"
    terraform state rm "$resource_address"
}

# 导入资源
import_resource() {
    local resource_address=$1
    local resource_id=$2
    
    if [ -z "$resource_address" ] || [ -z "$resource_id" ]; then
        echo "请提供资源地址和资源ID"
        echo "用法: import_resource <resource_address> <resource_id>"
        exit 1
    fi
    
    echo "导入资源: $resource_address ($resource_id)"
    terraform import "$resource_address" "$resource_id"
}

# 主函数
state_operations "$@"
```

## 企业级最佳实践

### CI/CD集成

```yaml
# .github/workflows/terraform.yml
name: Terraform Infrastructure

on:
  push:
    branches: [ main, develop ]
  pull_request:
    branches: [ main ]

env:
  TF_VERSION: 1.5.0
  
jobs:
  terraform:
    name: Terraform
    runs-on: ubuntu-latest
    
    strategy:
      matrix:
        environment: [dev, staging, prod]
        
    steps:
    - name: 检出代码
      uses: actions/checkout@v3
      
    - name: 设置Terraform
      uses: hashicorp/setup-terraform@v2
      with:
        terraform_version: ${{ env.TF_VERSION }}
        
    - name: 配置阿里云凭证
      env:
        ALICLOUD_ACCESS_KEY: ${{ secrets.ALICLOUD_ACCESS_KEY }}
        ALICLOUD_SECRET_KEY: ${{ secrets.ALICLOUD_SECRET_KEY }}
      run: |
        echo "配置阿里云访问凭证"
        
    - name: Terraform格式检查
      run: terraform fmt -check -recursive
      
    - name: Terraform初始化
      run: |
        cd environments/${{ matrix.environment }}
        terraform init
        
    - name: Terraform验证
      run: |
        cd environments/${{ matrix.environment }}
        terraform validate
        
    - name: Terraform安全扫描
      uses: aquasecurity/tfsec-action@v1.0.0
      with:
        soft_fail: true
        
    - name: Terraform规划
      id: plan
      run: |
        cd environments/${{ matrix.environment }}
        terraform plan -no-color -out=tfplan
        
    - name: 更新PR评论
      if: github.event_name == 'pull_request'
      uses: actions/github-script@v6
      with:
        script: |
          const output = `
          ## Terraform Plan - ${{ matrix.environment }}
          
          \`\`\`
          ${{ steps.plan.outputs.stdout }}
          \`\`\`
          `;
          
          github.rest.issues.createComment({
            issue_number: context.issue.number,
            owner: context.repo.owner,
            repo: context.repo.repo,
            body: output
          });
          
    - name: Terraform应用
      if: github.ref == 'refs/heads/main' && github.event_name == 'push'
      run: |
        cd environments/${{ matrix.environment }}
        terraform apply -auto-approve tfplan
        
    - name: 保存计划文件
      if: always()
      uses: actions/upload-artifact@v3
      with:
        name: terraform-plan-${{ matrix.environment }}
        path: environments/${{ matrix.environment }}/tfplan
```

### 安全扫描配置

```bash
#!/bin/bash
# Terraform安全扫描脚本

# 安全检查工具
security_scan() {
    echo "开始Terraform安全扫描，就像检查剧场安全一样"
    
    # 创建扫描报告目录
    mkdir -p security-reports
    
    # tfsec扫描
    echo "运行tfsec扫描..."
    if command -v tfsec &> /dev/null; then
        tfsec . --format json > security-reports/tfsec-report.json
        tfsec . --format junit > security-reports/tfsec-junit.xml
        echo "tfsec扫描完成"
    else
        echo "tfsec未安装，跳过扫描"
    fi
    
    # checkov扫描
    echo "运行checkov扫描..."
    if command -v checkov &> /dev/null; then
        checkov -d . --framework terraform --output json > security-reports/checkov-report.json
        checkov -d . --framework terraform --output junit > security-reports/checkov-junit.xml
        echo "checkov扫描完成"
    else
        echo "checkov未安装，跳过扫描"
    fi
    
    # terrascan扫描
    echo "运行terrascan扫描..."
    if command -v terrascan &> /dev/null; then
        terrascan scan -t aws -o json > security-reports/terrascan-report.json
        echo "terrascan扫描完成"
    else
        echo "terrascan未安装，跳过扫描"
    fi
    
    # 生成汇总报告
    generate_summary_report
}

# 生成汇总报告
generate_summary_report() {
    echo "生成安全扫描汇总报告"
    
    cat > security-reports/summary.md << 'EOF'
# Terraform安全扫描报告

## 扫描概览
本报告包含以下安全扫描工具的结果：
- tfsec: Terraform静态分析工具
- checkov: 基础设施即代码安全扫描
- terrascan: 合规性和安全扫描

## 修复建议
1. 高危问题需要立即修复
2. 中危问题需要在下个版本修复
3. 低危问题可以计划修复

## 扫描文件
- tfsec-report.json
- checkov-report.json  
- terrascan-report.json
EOF

    echo "安全扫描完成，报告保存在 security-reports/ 目录"
}

# 修复建议脚本
fix_suggestions() {
    cat << 'EOF'
# 常见安全问题修复建议

## 1. 敏感信息暴露
# 错误示例
variable "database_password" {
  default = "hardcoded_password"
}

# 正确示例  
variable "database_password" {
  description = "数据库密码"
  type        = string
  sensitive   = true
}

## 2. 安全组过于宽泛
# 错误示例
resource "alicloud_security_group_rule" "bad" {
  cidr_ip = "0.0.0.0/0"
  port_range = "1/65535"
}

# 正确示例
resource "alicloud_security_group_rule" "good" {
  cidr_ip = "10.0.0.0/8"
  port_range = "80/80"
}

## 3. 未启用加密
# 错误示例
resource "alicloud_oss_bucket" "bad" {
  bucket = "my-bucket"
}

# 正确示例
resource "alicloud_oss_bucket" "good" {
  bucket = "my-bucket"
  
  server_side_encryption_rule {
    sse_algorithm = "AES256"
  }
}

## 4. 缺少标签
# 正确示例
resource "alicloud_instance" "web" {
  # ... 其他配置
  
  tags = {
    Environment = var.environment
    Project     = var.project_name
    Owner       = var.owner
    ManagedBy   = "Terraform"
  }
}
EOF
}

# 主函数
main() {
    case "$1" in
        "scan")
            security_scan
            ;;
        "fix")
            fix_suggestions
            ;;
        *)
            echo "用法: $0 {scan|fix}"
            echo "scan: 运行安全扫描"
            echo "fix:  显示修复建议"
            ;;
    esac
}

main "$@"
```

---

> 这Terraform就像相声的剧本一样，写得好不好直接影响演出效果。基础设施即代码不仅仅是技术，更是一种思维方式。就像相声要有包袱有铺垫一样，Terraform要有模块有层次。掌握了这些技巧，您就能把复杂的基础设施管理得井井有条，就像台上台下都明明白白。

## 总结

1. **基础安装**：就像学相声要先练发声
2. **语法配置**：如同掌握相声的基本套路
3. **模块设计**：标准化的表演段子
4. **高级特性**：专业演员的高级技巧
5. **企业实践**：大剧院级别的管理
6. **安全扫描**：确保演出安全可靠

用好了Terraform，基础设施管理就像说相声一样轻松愉快！
