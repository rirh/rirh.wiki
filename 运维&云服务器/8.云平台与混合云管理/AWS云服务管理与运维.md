# AWS云服务管理与运维

> 话说这AWS啊，就像相声界的央视春晚，功能齐全，覆盖全球，就是有点贵。今天咱就聊聊怎么在AWS上搭台唱戏，让应用在云端跑得欢快。

## 🎯 AWS服务概览

### 核心计算服务
```mermaid
graph TD
    A[计算服务] --> B[EC2 - 弹性计算]
    A --> C[Lambda - 无服务器]
    A --> D[ECS - 容器服务]
    A --> E[EKS - Kubernetes]
    A --> F[Batch - 批处理]
    
    G[存储服务] --> H[S3 - 对象存储]
    G --> I[EBS - 块存储]
    G --> J[EFS - 文件系统]
    G --> K[Glacier - 归档存储]
    
    L[数据库服务] --> M[RDS - 关系数据库]
    L --> N[DynamoDB - NoSQL]
    L --> O[ElastiCache - 缓存]
    L --> P[Redshift - 数据仓库]
```

## 🚀 AWS环境快速搭建

### AWS CLI配置与管理
```bash
#!/bin/bash
# AWS环境一键配置脚本

# AWS CLI安装配置脚本
setup_aws_environment() {
    echo "开始配置AWS环境，就像搭建云端舞台"
    
    # 安装AWS CLI v2
    install_aws_cli() {
        echo "安装AWS CLI v2"
        
        if ! command -v aws &> /dev/null; then
            # Linux安装
            if [[ "$OSTYPE" == "linux-gnu"* ]]; then
                curl "https://awscli.amazonaws.com/awscli-exe-linux-x86_64.zip" -o "awscliv2.zip"
                unzip awscliv2.zip
                sudo ./aws/install
                rm -rf aws awscliv2.zip
            
            # macOS安装
            elif [[ "$OSTYPE" == "darwin"* ]]; then
                curl "https://awscli.amazonaws.com/AWSCLIV2.pkg" -o "AWSCLIV2.pkg"
                sudo installer -pkg AWSCLIV2.pkg -target /
                rm AWSCLIV2.pkg
            fi
        fi
        
        # 验证安装
        aws --version
    }
    
    # 配置AWS凭证
    configure_aws_credentials() {
        echo "配置AWS访问凭证"
        
        # 交互式配置
        echo "请输入AWS访问凭证信息:"
        read -p "AWS Access Key ID: " access_key
        read -s -p "AWS Secret Access Key: " secret_key
        echo
        read -p "Default region (us-west-2): " region
        region=${region:-us-west-2}
        read -p "Default output format (json): " output_format
        output_format=${output_format:-json}
        
        # 配置默认profile
        aws configure set aws_access_key_id "$access_key"
        aws configure set aws_secret_access_key "$secret_key"
        aws configure set default.region "$region"
        aws configure set default.output "$output_format"
        
        # 验证配置
        echo "验证AWS配置..."
        aws sts get-caller-identity
    }
    
    # 配置多profile环境
    setup_multiple_profiles() {
        echo "配置多环境profile"
        
        # 开发环境
        aws configure set aws_access_key_id "$DEV_ACCESS_KEY" --profile dev
        aws configure set aws_secret_access_key "$DEV_SECRET_KEY" --profile dev
        aws configure set default.region "us-west-2" --profile dev
        
        # 生产环境
        aws configure set aws_access_key_id "$PROD_ACCESS_KEY" --profile prod
        aws configure set aws_secret_access_key "$PROD_SECRET_KEY" --profile prod
        aws configure set default.region "us-east-1" --profile prod
        
        # 列出所有profile
        echo "已配置的profiles:"
        aws configure list-profiles
    }
    
    install_aws_cli
    configure_aws_credentials
    setup_multiple_profiles
}
```

## 💻 EC2实例管理

### 自动化EC2部署脚本
```bash
#!/bin/bash
# EC2实例自动化管理脚本

# EC2实例管理功能集合
manage_ec2_instances() {
    local action="$1"
    local instance_type="${2:-t3.micro}"
    local key_name="${3:-my-key-pair}"
    
    case "$action" in
        "create")
            create_ec2_instance "$instance_type" "$key_name"
            ;;
        "list")
            list_ec2_instances
            ;;
        "start")
            start_ec2_instances "$2"
            ;;
        "stop")
            stop_ec2_instances "$2"
            ;;
        "terminate")
            terminate_ec2_instances "$2"
            ;;
        "monitor")
            monitor_ec2_instances
            ;;
        *)
            echo "用法: $0 {create|list|start|stop|terminate|monitor} [参数]"
            ;;
    esac
}

# 创建EC2实例
create_ec2_instance() {
    local instance_type="$1"
    local key_name="$2"
    
    echo "创建EC2实例，配置: $instance_type"
    
    # 获取最新Amazon Linux 2 AMI
    ami_id=$(aws ec2 describe-images \
        --owners amazon \
        --filters "Name=name,Values=amzn2-ami-hvm-*-x86_64-gp2" \
        --query 'Images[*].[ImageId,CreationDate]' \
        --output text | sort -k2 -r | head -n1 | cut -f1)
    
    echo "使用AMI: $ami_id"
    
    # 创建安全组
    security_group_id=$(create_security_group)
    
    # 启动实例
    instance_id=$(aws ec2 run-instances \
        --image-id "$ami_id" \
        --instance-type "$instance_type" \
        --key-name "$key_name" \
        --security-group-ids "$security_group_id" \
        --user-data file://user-data.sh \
        --tag-specifications "ResourceType=instance,Tags=[{Key=Name,Value=Web-Server-$(date +%Y%m%d)},{Key=Environment,Value=Dev}]" \
        --query 'Instances[0].InstanceId' \
        --output text)
    
    echo "实例创建成功: $instance_id"
    
    # 等待实例启动
    echo "等待实例启动..."
    aws ec2 wait instance-running --instance-ids "$instance_id"
    
    # 获取实例信息
    instance_info=$(aws ec2 describe-instances \
        --instance-ids "$instance_id" \
        --query 'Reservations[0].Instances[0].[PublicIpAddress,PrivateIpAddress,State.Name]' \
        --output text)
    
    echo "实例信息:"
    echo "  实例ID: $instance_id"
    echo "  公网IP: $(echo $instance_info | cut -f1)"
    echo "  私网IP: $(echo $instance_info | cut -f2)"
    echo "  状态: $(echo $instance_info | cut -f3)"
}

# 创建安全组
create_security_group() {
    local sg_name="web-server-sg-$(date +%Y%m%d%H%M%S)"
    
    # 创建安全组
    security_group_id=$(aws ec2 create-security-group \
        --group-name "$sg_name" \
        --description "Web server security group" \
        --query 'GroupId' \
        --output text)
    
    # 添加规则
    aws ec2 authorize-security-group-ingress \
        --group-id "$security_group_id" \
        --protocol tcp \
        --port 22 \
        --cidr 0.0.0.0/0
    
    aws ec2 authorize-security-group-ingress \
        --group-id "$security_group_id" \
        --protocol tcp \
        --port 80 \
        --cidr 0.0.0.0/0
    
    aws ec2 authorize-security-group-ingress \
        --group-id "$security_group_id" \
        --protocol tcp \
        --port 443 \
        --cidr 0.0.0.0/0
    
    echo "$security_group_id"
}

# 列出EC2实例
list_ec2_instances() {
    echo "AWS EC2实例列表:"
    aws ec2 describe-instances \
        --query 'Reservations[*].Instances[*].[InstanceId,ImageId,InstanceType,State.Name,PublicIpAddress,Tags[?Key==`Name`].Value|[0]]' \
        --output table
}

# 批量启动实例
start_ec2_instances() {
    local instance_ids="$1"
    
    if [[ -z "$instance_ids" ]]; then
        echo "请提供实例ID，多个实例用空格分隔"
        return 1
    fi
    
    echo "启动实例: $instance_ids"
    aws ec2 start-instances --instance-ids $instance_ids
    
    echo "等待实例启动..."
    aws ec2 wait instance-running --instance-ids $instance_ids
    echo "实例启动完成"
}

# 批量停止实例
stop_ec2_instances() {
    local instance_ids="$1"
    
    if [[ -z "$instance_ids" ]]; then
        echo "请提供实例ID，多个实例用空格分隔"
        return 1
    fi
    
    echo "停止实例: $instance_ids"
    aws ec2 stop-instances --instance-ids $instance_ids
    
    echo "等待实例停止..."
    aws ec2 wait instance-stopped --instance-ids $instance_ids
    echo "实例停止完成"
}

# 实例监控
monitor_ec2_instances() {
    echo "EC2实例资源使用监控"
    
    # 获取所有运行中的实例
    instance_ids=$(aws ec2 describe-instances \
        --filters "Name=instance-state-name,Values=running" \
        --query 'Reservations[*].Instances[*].InstanceId' \
        --output text)
    
    for instance_id in $instance_ids; do
        echo "=== 实例 $instance_id ==="
        
        # CPU使用率
        cpu_utilization=$(aws cloudwatch get-metric-statistics \
            --namespace AWS/EC2 \
            --metric-name CPUUtilization \
            --dimensions Name=InstanceId,Value="$instance_id" \
            --start-time $(date -u -d '1 hour ago' +%Y-%m-%dT%H:%M:%S) \
            --end-time $(date -u +%Y-%m-%dT%H:%M:%S) \
            --period 300 \
            --statistics Average \
            --query 'Datapoints[*].Average' \
            --output text | awk '{sum+=$1; count++} END {if(count>0) print sum/count; else print 0}')
        
        echo "  平均CPU使用率: ${cpu_utilization}%"
        
        # 网络输入/输出
        network_in=$(aws cloudwatch get-metric-statistics \
            --namespace AWS/EC2 \
            --metric-name NetworkIn \
            --dimensions Name=InstanceId,Value="$instance_id" \
            --start-time $(date -u -d '1 hour ago' +%Y-%m-%dT%H:%M:%S) \
            --end-time $(date -u +%Y-%m-%dT%H:%M:%S) \
            --period 300 \
            --statistics Sum \
            --query 'Datapoints[*].Sum' \
            --output text | awk '{sum+=$1} END {print sum/1024/1024}')
        
        echo "  网络输入: ${network_in} MB"
        echo ""
    done
}
```

### EC2用户数据脚本
```bash
#!/bin/bash
# user-data.sh - EC2实例初始化脚本

# 系统初始化
echo "开始初始化EC2实例..."

# 更新系统
yum update -y

# 安装基础软件
yum install -y \
    htop \
    git \
    wget \
    curl \
    vim \
    docker \
    nginx

# 启动Docker服务
systemctl start docker
systemctl enable docker
usermod -aG docker ec2-user

# 配置Nginx
systemctl start nginx
systemctl enable nginx

# 创建简单的健康检查页面
cat > /var/www/html/health.html << 'EOF'
<!DOCTYPE html>
<html>
<head>
    <title>Server Health Check</title>
</head>
<body>
    <h1>Server is Running!</h1>
    <p>Instance ID: <span id="instance-id"></span></p>
    <p>Local Time: <span id="local-time"></span></p>
    <script>
        // 获取实例元数据
        fetch('http://169.254.169.254/latest/meta-data/instance-id')
            .then(response => response.text())
            .then(data => {
                document.getElementById('instance-id').textContent = data;
            });
        
        // 显示当前时间
        document.getElementById('local-time').textContent = new Date().toLocaleString();
    </script>
</body>
</html>
EOF

# 安装CloudWatch Agent
wget https://s3.amazonaws.com/amazoncloudwatch-agent/amazon_linux/amd64/latest/amazon-cloudwatch-agent.rpm
rpm -U ./amazon-cloudwatch-agent.rpm

# CloudWatch Agent配置
cat > /opt/aws/amazon-cloudwatch-agent/etc/amazon-cloudwatch-agent.json << 'EOF'
{
    "metrics": {
        "namespace": "CWAgent",
        "metrics_collected": {
            "cpu": {
                "measurement": [
                    "cpu_usage_idle",
                    "cpu_usage_iowait",
                    "cpu_usage_user",
                    "cpu_usage_system"
                ],
                "metrics_collection_interval": 60
            },
            "disk": {
                "measurement": [
                    "used_percent"
                ],
                "metrics_collection_interval": 60,
                "resources": [
                    "*"
                ]
            },
            "diskio": {
                "measurement": [
                    "io_time"
                ],
                "metrics_collection_interval": 60,
                "resources": [
                    "*"
                ]
            },
            "mem": {
                "measurement": [
                    "mem_used_percent"
                ],
                "metrics_collection_interval": 60
            }
        }
    },
    "logs": {
        "logs_collected": {
            "files": {
                "collect_list": [
                    {
                        "file_path": "/var/log/messages",
                        "log_group_name": "/aws/ec2/var/log/messages",
                        "log_stream_name": "{instance_id}"
                    },
                    {
                        "file_path": "/var/log/nginx/access.log",
                        "log_group_name": "/aws/ec2/nginx/access",
                        "log_stream_name": "{instance_id}"
                    }
                ]
            }
        }
    }
}
EOF

# 启动CloudWatch Agent
/opt/aws/amazon-cloudwatch-agent/bin/amazon-cloudwatch-agent-ctl \
    -a fetch-config \
    -m ec2 \
    -c file:/opt/aws/amazon-cloudwatch-agent/etc/amazon-cloudwatch-agent.json \
    -s

echo "EC2实例初始化完成！"
```

## 📦 S3存储管理

### S3自动化管理脚本
```bash
#!/bin/bash
# S3存储管理工具集

# S3管理主函数
manage_s3_storage() {
    local action="$1"
    local bucket_name="$2"
    
    case "$action" in
        "create-bucket")
            create_s3_bucket "$bucket_name"
            ;;
        "sync-folder")
            sync_folder_to_s3 "$bucket_name" "$3"
            ;;
        "backup-database")
            backup_database_to_s3 "$bucket_name"
            ;;
        "setup-cdn")
            setup_cloudfront_cdn "$bucket_name"
            ;;
        "lifecycle")
            setup_lifecycle_policy "$bucket_name"
            ;;
        "monitor")
            monitor_s3_usage "$bucket_name"
            ;;
        *)
            echo "用法: $0 {create-bucket|sync-folder|backup-database|setup-cdn|lifecycle|monitor} [参数]"
            ;;
    esac
}

# 创建S3存储桶
create_s3_bucket() {
    local bucket_name="$1"
    local region="${AWS_DEFAULT_REGION:-us-west-2}"
    
    if [[ -z "$bucket_name" ]]; then
        echo "请提供存储桶名称"
        return 1
    fi
    
    echo "创建S3存储桶: $bucket_name"
    
    # 创建存储桶
    if [[ "$region" == "us-east-1" ]]; then
        aws s3api create-bucket --bucket "$bucket_name"
    else
        aws s3api create-bucket \
            --bucket "$bucket_name" \
            --region "$region" \
            --create-bucket-configuration LocationConstraint="$region"
    fi
    
    # 启用版本控制
    aws s3api put-bucket-versioning \
        --bucket "$bucket_name" \
        --versioning-configuration Status=Enabled
    
    # 配置服务端加密
    aws s3api put-bucket-encryption \
        --bucket "$bucket_name" \
        --server-side-encryption-configuration '{
            "Rules": [
                {
                    "ApplyServerSideEncryptionByDefault": {
                        "SSEAlgorithm": "AES256"
                    }
                }
            ]
        }'
    
    # 阻止公共访问
    aws s3api put-public-access-block \
        --bucket "$bucket_name" \
        --public-access-block-configuration \
        BlockPublicAcls=true,IgnorePublicAcls=true,BlockPublicPolicy=true,RestrictPublicBuckets=true
    
    echo "存储桶创建完成: s3://$bucket_name"
}

# 文件夹同步到S3
sync_folder_to_s3() {
    local bucket_name="$1"
    local local_folder="$2"
    
    if [[ -z "$bucket_name" || -z "$local_folder" ]]; then
        echo "请提供存储桶名称和本地文件夹路径"
        return 1
    fi
    
    echo "同步文件夹到S3: $local_folder -> s3://$bucket_name"
    
    # 同步文件（删除远程多余文件）
    aws s3 sync "$local_folder" "s3://$bucket_name" \
        --delete \
        --exclude "*.tmp" \
        --exclude ".DS_Store" \
        --storage-class STANDARD_IA
    
    echo "同步完成"
}

# 数据库备份到S3
backup_database_to_s3() {
    local bucket_name="$1"
    local timestamp=$(date +%Y%m%d_%H%M%S)
    local backup_file="database_backup_$timestamp.sql.gz"
    
    echo "开始数据库备份到S3"
    
    # 创建数据库备份
    mysqldump -u root -p"$DB_PASSWORD" \
        --all-databases \
        --single-transaction \
        --routines \
        --triggers | gzip > "/tmp/$backup_file"
    
    # 上传到S3
    aws s3 cp "/tmp/$backup_file" "s3://$bucket_name/backups/database/$backup_file" \
        --storage-class GLACIER
    
    # 清理本地文件
    rm "/tmp/$backup_file"
    
    echo "数据库备份完成: s3://$bucket_name/backups/database/$backup_file"
}

# 设置CloudFront CDN
setup_cloudfront_cdn() {
    local bucket_name="$1"
    
    echo "为S3存储桶设置CloudFront CDN"
    
    # 创建CloudFront分发
    distribution_config='{
        "CallerReference": "'$(date +%s)'",
        "Comment": "CDN for '$bucket_name'",
        "DefaultCacheBehavior": {
            "TargetOriginId": "'$bucket_name'",
            "ViewerProtocolPolicy": "redirect-to-https",
            "TrustedSigners": {
                "Enabled": false,
                "Quantity": 0
            },
            "ForwardedValues": {
                "QueryString": false,
                "Cookies": {"Forward": "none"}
            },
            "MinTTL": 0,
            "DefaultTTL": 86400,
            "MaxTTL": 31536000
        },
        "Origins": {
            "Quantity": 1,
            "Items": [
                {
                    "Id": "'$bucket_name'",
                    "DomainName": "'$bucket_name'.s3.amazonaws.com",
                    "S3OriginConfig": {
                        "OriginAccessIdentity": ""
                    }
                }
            ]
        },
        "Enabled": true
    }'
    
    distribution_id=$(aws cloudfront create-distribution \
        --distribution-config "$distribution_config" \
        --query 'Distribution.Id' \
        --output text)
    
    echo "CloudFront分发创建成功: $distribution_id"
}
```

## ⚡ Lambda无服务器管理

### Lambda函数自动化部署
```python
#!/usr/bin/env python3
# lambda_deploy.py - Lambda函数自动化部署脚本

import boto3
import zipfile
import json
import os
import time
from pathlib import Path

class LambdaManager:
    def __init__(self, region='us-west-2'):
        self.lambda_client = boto3.client('lambda', region_name=region)
        self.iam_client = boto3.client('iam', region_name=region)
        self.region = region
    
    def create_lambda_role(self, role_name):
        """创建Lambda执行角色"""
        trust_policy = {
            "Version": "2012-10-17",
            "Statement": [
                {
                    "Effect": "Allow",
                    "Principal": {
                        "Service": "lambda.amazonaws.com"
                    },
                    "Action": "sts:AssumeRole"
                }
            ]
        }
        
        try:
            response = self.iam_client.create_role(
                RoleName=role_name,
                AssumeRolePolicyDocument=json.dumps(trust_policy),
                Description='Lambda execution role'
            )
            
            # 附加基础执行策略
            self.iam_client.attach_role_policy(
                RoleName=role_name,
                PolicyArn='arn:aws:iam::aws:policy/service-role/AWSLambdaBasicExecutionRole'
            )
            
            print(f"Lambda角色创建成功: {role_name}")
            return response['Role']['Arn']
            
        except self.iam_client.exceptions.EntityAlreadyExistsException:
            response = self.iam_client.get_role(RoleName=role_name)
            return response['Role']['Arn']
    
    def package_function(self, function_path, output_path):
        """打包Lambda函数"""
        print(f"打包Lambda函数: {function_path}")
        
        with zipfile.ZipFile(output_path, 'w', zipfile.ZIP_DEFLATED) as zip_file:
            for root, dirs, files in os.walk(function_path):
                for file in files:
                    file_path = os.path.join(root, file)
                    arc_path = os.path.relpath(file_path, function_path)
                    zip_file.write(file_path, arc_path)
        
        print(f"函数打包完成: {output_path}")
        return output_path
    
    def deploy_function(self, function_name, handler, runtime, zip_path, role_arn, 
                       environment_vars=None, timeout=30, memory_size=128):
        """部署Lambda函数"""
        with open(zip_path, 'rb') as zip_file:
            zip_content = zip_file.read()
        
        function_config = {
            'FunctionName': function_name,
            'Runtime': runtime,
            'Role': role_arn,
            'Handler': handler,
            'Code': {'ZipFile': zip_content},
            'Timeout': timeout,
            'MemorySize': memory_size,
            'Publish': True
        }
        
        if environment_vars:
            function_config['Environment'] = {'Variables': environment_vars}
        
        try:
            response = self.lambda_client.create_function(**function_config)
            print(f"Lambda函数创建成功: {function_name}")
            return response
            
        except self.lambda_client.exceptions.ResourceConflictException:
            # 更新已存在的函数
            print(f"更新已存在的Lambda函数: {function_name}")
            
            # 更新函数代码
            self.lambda_client.update_function_code(
                FunctionName=function_name,
                ZipFile=zip_content
            )
            
            # 更新函数配置
            config_update = {
                'FunctionName': function_name,
                'Runtime': runtime,
                'Role': role_arn,
                'Handler': handler,
                'Timeout': timeout,
                'MemorySize': memory_size
            }
            
            if environment_vars:
                config_update['Environment'] = {'Variables': environment_vars}
            
            response = self.lambda_client.update_function_configuration(**config_update)
            return response
    
    def create_api_gateway_trigger(self, function_name, api_name):
        """为Lambda函数创建API Gateway触发器"""
        apigateway_client = boto3.client('apigateway', region_name=self.region)
        
        # 创建API Gateway
        api_response = apigateway_client.create_rest_api(
            name=api_name,
            description=f'API Gateway for {function_name}'
        )
        api_id = api_response['id']
        
        # 获取根资源ID
        resources = apigateway_client.get_resources(restApiId=api_id)
        root_resource_id = resources['items'][0]['id']
        
        # 创建方法
        apigateway_client.put_method(
            restApiId=api_id,
            resourceId=root_resource_id,
            httpMethod='POST',
            authorizationType='NONE'
        )
        
        # 设置集成
        lambda_uri = f'arn:aws:apigateway:{self.region}:lambda:path/2015-03-31/functions/arn:aws:lambda:{self.region}:123456789012:function:{function_name}/invocations'
        
        apigateway_client.put_integration(
            restApiId=api_id,
            resourceId=root_resource_id,
            httpMethod='POST',
            type='AWS_PROXY',
            integrationHttpMethod='POST',
            uri=lambda_uri
        )
        
        # 部署API
        apigateway_client.create_deployment(
            restApiId=api_id,
            stageName='prod'
        )
        
        # 添加Lambda权限
        self.lambda_client.add_permission(
            FunctionName=function_name,
            StatementId='api-gateway-invoke',
            Action='lambda:InvokeFunction',
            Principal='apigateway.amazonaws.com',
            SourceArn=f'arn:aws:execute-api:{self.region}:123456789012:{api_id}/*/*'
        )
        
        api_url = f'https://{api_id}.execute-api.{self.region}.amazonaws.com/prod'
        print(f"API Gateway创建成功: {api_url}")
        return api_url
    
    def monitor_function(self, function_name):
        """监控Lambda函数"""
        cloudwatch = boto3.client('cloudwatch', region_name=self.region)
        
        # 获取函数调用次数
        response = cloudwatch.get_metric_statistics(
            Namespace='AWS/Lambda',
            MetricName='Invocations',
            Dimensions=[
                {
                    'Name': 'FunctionName',
                    'Value': function_name
                }
            ],
            StartTime=time.time() - 3600,  # 过去1小时
            EndTime=time.time(),
            Period=300,
            Statistics=['Sum']
        )
        
        total_invocations = sum([point['Sum'] for point in response['Datapoints']])
        print(f"过去1小时调用次数: {total_invocations}")
        
        # 获取错误率
        error_response = cloudwatch.get_metric_statistics(
            Namespace='AWS/Lambda',
            MetricName='Errors',
            Dimensions=[
                {
                    'Name': 'FunctionName',
                    'Value': function_name
                }
            ],
            StartTime=time.time() - 3600,
            EndTime=time.time(),
            Period=300,
            Statistics=['Sum']
        )
        
        total_errors = sum([point['Sum'] for point in error_response['Datapoints']])
        error_rate = (total_errors / total_invocations * 100) if total_invocations > 0 else 0
        print(f"错误率: {error_rate:.2f}%")

# 使用示例
if __name__ == "__main__":
    # 初始化管理器
    lambda_manager = LambdaManager()
    
    # 创建执行角色
    role_arn = lambda_manager.create_lambda_role('lambda-execution-role')
    
    # 等待角色创建完成
    time.sleep(10)
    
    # 部署示例函数
    function_name = 'hello-world-function'
    
    # 打包函数
    zip_path = lambda_manager.package_function('./lambda_functions/hello_world', '/tmp/hello_world.zip')
    
    # 部署函数
    lambda_manager.deploy_function(
        function_name=function_name,
        handler='lambda_function.lambda_handler',
        runtime='python3.9',
        zip_path=zip_path,
        role_arn=role_arn,
        environment_vars={'ENV': 'production'},
        timeout=30,
        memory_size=256
    )
    
    # 创建API Gateway触发器
    api_url = lambda_manager.create_api_gateway_trigger(function_name, 'hello-world-api')
    
    print(f"部署完成！API端点: {api_url}")
```

## 📊 CloudWatch监控与告警

### 综合监控脚本
```bash
#!/bin/bash
# AWS CloudWatch监控和告警自动化脚本

# CloudWatch监控管理
setup_cloudwatch_monitoring() {
    echo "配置AWS CloudWatch监控和告警"
    
    # 创建SNS主题用于告警通知
    create_sns_topic() {
        local topic_name="aws-monitoring-alerts"
        local email="admin@company.com"
        
        # 创建SNS主题
        topic_arn=$(aws sns create-topic \
            --name "$topic_name" \
            --query 'TopicArn' \
            --output text)
        
        # 订阅邮件通知
        aws sns subscribe \
            --topic-arn "$topic_arn" \
            --protocol email \
            --notification-endpoint "$email"
        
        echo "SNS主题创建成功: $topic_arn"
        echo "$topic_arn"
    }
    
    # 创建EC2监控告警
    create_ec2_alarms() {
        local topic_arn="$1"
        
        # 获取所有运行中的实例
        instance_ids=$(aws ec2 describe-instances \
            --filters "Name=instance-state-name,Values=running" \
            --query 'Reservations[*].Instances[*].InstanceId' \
            --output text)
        
        for instance_id in $instance_ids; do
            echo "为实例 $instance_id 创建监控告警"
            
            # CPU使用率告警
            aws cloudwatch put-metric-alarm \
                --alarm-name "EC2-HighCPU-$instance_id" \
                --alarm-description "EC2 instance high CPU usage" \
                --metric-name CPUUtilization \
                --namespace AWS/EC2 \
                --statistic Average \
                --period 300 \
                --threshold 80 \
                --comparison-operator GreaterThanThreshold \
                --evaluation-periods 2 \
                --alarm-actions "$topic_arn" \
                --dimensions Name=InstanceId,Value="$instance_id"
            
            # 磁盘使用率告警（需要CloudWatch Agent）
            aws cloudwatch put-metric-alarm \
                --alarm-name "EC2-HighDisk-$instance_id" \
                --alarm-description "EC2 instance high disk usage" \
                --metric-name disk_used_percent \
                --namespace CWAgent \
                --statistic Average \
                --period 300 \
                --threshold 90 \
                --comparison-operator GreaterThanThreshold \
                --evaluation-periods 1 \
                --alarm-actions "$topic_arn" \
                --dimensions Name=InstanceId,Value="$instance_id",Name=device,Value="/dev/xvda1",Name=fstype,Value=ext4,Name=path,Value="/"
            
            # 内存使用率告警
            aws cloudwatch put-metric-alarm \
                --alarm-name "EC2-HighMemory-$instance_id" \
                --alarm-description "EC2 instance high memory usage" \
                --metric-name mem_used_percent \
                --namespace CWAgent \
                --statistic Average \
                --period 300 \
                --threshold 85 \
                --comparison-operator GreaterThanThreshold \
                --evaluation-periods 2 \
                --alarm-actions "$topic_arn" \
                --dimensions Name=InstanceId,Value="$instance_id"
        done
    }
    
    # 创建RDS监控告警
    create_rds_alarms() {
        local topic_arn="$1"
        
        # 获取所有RDS实例
        db_instances=$(aws rds describe-db-instances \
            --query 'DBInstances[*].DBInstanceIdentifier' \
            --output text)
        
        for db_instance in $db_instances; do
            echo "为RDS实例 $db_instance 创建监控告警"
            
            # CPU使用率告警
            aws cloudwatch put-metric-alarm \
                --alarm-name "RDS-HighCPU-$db_instance" \
                --alarm-description "RDS instance high CPU usage" \
                --metric-name CPUUtilization \
                --namespace AWS/RDS \
                --statistic Average \
                --period 300 \
                --threshold 80 \
                --comparison-operator GreaterThanThreshold \
                --evaluation-periods 2 \
                --alarm-actions "$topic_arn" \
                --dimensions Name=DBInstanceIdentifier,Value="$db_instance"
            
            # 连接数告警
            aws cloudwatch put-metric-alarm \
                --alarm-name "RDS-HighConnections-$db_instance" \
                --alarm-description "RDS instance high connection count" \
                --metric-name DatabaseConnections \
                --namespace AWS/RDS \
                --statistic Average \
                --period 300 \
                --threshold 80 \
                --comparison-operator GreaterThanThreshold \
                --evaluation-periods 2 \
                --alarm-actions "$topic_arn" \
                --dimensions Name=DBInstanceIdentifier,Value="$db_instance"
        done
    }
    
    # 执行监控设置
    topic_arn=$(create_sns_topic)
    create_ec2_alarms "$topic_arn"
    create_rds_alarms "$topic_arn"
    
    echo "CloudWatch监控和告警配置完成"
}

# 自定义监控指标
send_custom_metrics() {
    local namespace="Custom/Application"
    local metric_name="$1"
    local value="$2"
    local unit="${3:-Count}"
    
    aws cloudwatch put-metric-data \
        --namespace "$namespace" \
        --metric-data MetricName="$metric_name",Value="$value",Unit="$unit"
}

# 监控日志分析
analyze_application_logs() {
    local log_group="/aws/ec2/application"
    local start_time=$(date -d '1 hour ago' --iso-8601)
    local end_time=$(date --iso-8601)
    
    # 查询错误日志
    error_count=$(aws logs filter-log-events \
        --log-group-name "$log_group" \
        --start-time "$(date -d "$start_time" +%s)000" \
        --end-time "$(date -d "$end_time" +%s)000" \
        --filter-pattern "ERROR" \
        --query 'length(events)' \
        --output text)
    
    # 发送自定义指标
    send_custom_metrics "ErrorCount" "$error_count" "Count"
    
    echo "过去1小时错误日志数量: $error_count"
}

# 执行监控设置
setup_cloudwatch_monitoring
```

---

> AWS这套云服务啊，就像相声界的全套行头，什么都有，就看你会不会用。掌握了这些脚本和技巧，在AWS上搭建应用就像说相声一样，行云流水，游刃有余！记住，云计算的精髓就是"按需使用，用完就走"，别让钞票像流水一样哗哗地流！
