# Jenkins持续集成与部署

> 话说这Jenkins啊，就像相声界的老艺术家，看着其貌不扬，但功夫深厚。今天咱就聊聊怎么用Jenkins把代码从开发到上线变成一场精彩的连续剧。

## 基础环境搭建

### Docker化Jenkins部署
现在谁还手工安装啊，Docker一键部署，省心省力：

```bash
#!/bin/bash
# Jenkins Docker部署脚本 - 一键搞定

# 环境检查
check_environment() {
    echo "检查环境，就像验票入场一样"
    
    # 检查Docker
    if ! command -v docker &> /dev/null; then
        echo "Docker未安装，这就像演员没上台一样"
        exit 1
    fi
    
    # 检查Docker Compose
    if ! command -v docker-compose &> /dev/null; then
        echo "Docker Compose未安装，需要先装上"
        curl -L "https://github.com/docker/compose/releases/latest/download/docker-compose-$(uname -s)-$(uname -m)" -o /usr/local/bin/docker-compose
        chmod +x /usr/local/bin/docker-compose
    fi
    
    echo "环境检查完成，可以开始表演了"
}

# 创建Jenkins配置
create_jenkins_config() {
    echo "创建Jenkins配置文件"
    
    # 创建项目目录
    mkdir -p jenkins-stack/{jenkins_home,nginx,ssl,backup}
    cd jenkins-stack
    
    # Docker Compose配置
    cat > docker-compose.yml << 'EOF'
version: '3.8'

services:
  jenkins:
    image: jenkins/jenkins:lts-jdk11
    container_name: jenkins-master
    restart: unless-stopped
    user: root
    ports:
      - "50000:50000"
    volumes:
      - ./jenkins_home:/var/jenkins_home
      - /var/run/docker.sock:/var/run/docker.sock
      - /usr/bin/docker:/usr/bin/docker
    environment:
      - JAVA_OPTS=-Djenkins.install.runSetupWizard=false
      - JENKINS_OPTS=--httpPort=8080
    networks:
      - jenkins-network
      
  nginx:
    image: nginx:alpine
    container_name: jenkins-nginx
    restart: unless-stopped
    ports:
      - "80:80"
      - "443:443"
    volumes:
      - ./nginx/nginx.conf:/etc/nginx/nginx.conf
      - ./nginx/conf.d:/etc/nginx/conf.d
      - ./ssl:/etc/nginx/ssl
    depends_on:
      - jenkins
    networks:
      - jenkins-network
      
  # Jenkins代理节点
  jenkins-agent:
    image: jenkins/inbound-agent:latest
    container_name: jenkins-agent-1
    restart: unless-stopped
    environment:
      - JENKINS_URL=http://jenkins:8080
      - JENKINS_SECRET=${JENKINS_AGENT_SECRET}
      - JENKINS_AGENT_NAME=agent-1
      - JENKINS_AGENT_WORKDIR=/home/jenkins/agent
    volumes:
      - ./agent_workdir:/home/jenkins/agent
      - /var/run/docker.sock:/var/run/docker.sock
    depends_on:
      - jenkins
    networks:
      - jenkins-network

networks:
  jenkins-network:
    driver: bridge
EOF

    # Nginx配置
    cat > nginx/nginx.conf << 'EOF'
user nginx;
worker_processes auto;
error_log /var/log/nginx/error.log;
pid /run/nginx.pid;

events {
    worker_connections 1024;
    use epoll;
    multi_accept on;
}

http {
    log_format main '$remote_addr - $remote_user [$time_local] "$request" '
                    '$status $body_bytes_sent "$http_referer" '
                    '"$http_user_agent" "$http_x_forwarded_for"';

    access_log /var/log/nginx/access.log main;

    sendfile on;
    tcp_nopush on;
    tcp_nodelay on;
    keepalive_timeout 65;
    types_hash_max_size 2048;
    client_max_body_size 100m;

    include /etc/nginx/mime.types;
    default_type application/octet-stream;

    # Gzip压缩
    gzip on;
    gzip_vary on;
    gzip_min_length 1000;
    gzip_proxied expired no-cache no-store private auth;
    gzip_types text/plain text/css application/json application/javascript text/xml application/xml application/xml+rss text/javascript;

    include /etc/nginx/conf.d/*.conf;
}
EOF

    # Jenkins反向代理配置
    cat > nginx/conf.d/jenkins.conf << 'EOF'
upstream jenkins {
    server jenkins:8080;
}

server {
    listen 80;
    server_name jenkins.company.com;
    
    # 重定向到HTTPS
    return 301 https://$server_name$request_uri;
}

server {
    listen 443 ssl http2;
    server_name jenkins.company.com;
    
    # SSL配置
    ssl_certificate /etc/nginx/ssl/jenkins.crt;
    ssl_certificate_key /etc/nginx/ssl/jenkins.key;
    ssl_protocols TLSv1.2 TLSv1.3;
    ssl_ciphers HIGH:!aNULL:!MD5;
    ssl_prefer_server_ciphers on;
    
    # 安全头
    add_header X-Frame-Options DENY;
    add_header X-Content-Type-Options nosniff;
    add_header X-XSS-Protection "1; mode=block";
    add_header Strict-Transport-Security "max-age=31536000; includeSubDomains";
    
    # Jenkins代理配置
    location / {
        proxy_pass http://jenkins;
        proxy_set_header Host $host;
        proxy_set_header X-Real-IP $remote_addr;
        proxy_set_header X-Forwarded-For $proxy_add_x_forwarded_for;
        proxy_set_header X-Forwarded-Proto $scheme;
        proxy_set_header X-Forwarded-Port $server_port;
        
        # WebSocket支持
        proxy_http_version 1.1;
        proxy_set_header Upgrade $http_upgrade;
        proxy_set_header Connection "upgrade";
        
        # 超时设置
        proxy_connect_timeout 60s;
        proxy_send_timeout 60s;
        proxy_read_timeout 60s;
        
        # 缓冲区设置
        proxy_buffering off;
        proxy_request_buffering off;
    }
    
    # 静态资源缓存
    location ~* \.(css|js|png|jpg|jpeg|gif|ico|svg)$ {
        proxy_pass http://jenkins;
        expires 1y;
        add_header Cache-Control "public, immutable";
    }
}
EOF

    # 环境变量文件
    cat > .env << 'EOF'
# Jenkins配置
JENKINS_ADMIN_USER=admin
JENKINS_ADMIN_PASSWORD=StrongPassword123!
JENKINS_AGENT_SECRET=your-secret-key-here

# 数据库配置（如果使用外部数据库）
DB_HOST=localhost
DB_PORT=5432
DB_NAME=jenkins
DB_USER=jenkins
DB_PASSWORD=jenkins_password
EOF

    echo "Jenkins配置文件创建完成"
}

# 初始化Jenkins
initialize_jenkins() {
    echo "初始化Jenkins，就像调试音响设备"
    
    # 生成SSL证书（自签名，生产环境请使用正式证书）
    if [ ! -f ssl/jenkins.crt ]; then
        echo "生成SSL证书..."
        openssl req -x509 -nodes -days 365 -newkey rsa:2048 \
            -keyout ssl/jenkins.key \
            -out ssl/jenkins.crt \
            -subj "/C=CN/ST=Beijing/L=Beijing/O=Company/CN=jenkins.company.com"
    fi
    
    # 设置权限
    sudo chown -R 1000:1000 jenkins_home
    chmod 755 jenkins_home
    
    # 启动Jenkins
    docker-compose up -d
    
    # 等待Jenkins启动
    echo "等待Jenkins启动，这需要点时间，就像演员准备上台"
    sleep 30
    
    # 获取初始密码
    if [ -f jenkins_home/secrets/initialAdminPassword ]; then
        echo "Jenkins初始密码："
        cat jenkins_home/secrets/initialAdminPassword
    fi
    
    echo "Jenkins启动完成！"
    echo "访问地址: https://jenkins.company.com"
    echo "或者直接访问: http://localhost:8080"
}

# 安装插件脚本
install_plugins() {
    echo "安装Jenkins插件，就像给演员配道具"
    
    # 创建插件列表
    cat > jenkins_home/plugins.txt << 'EOF'
# 基础插件
blueocean:latest
pipeline-stage-view:latest
build-pipeline-plugin:latest

# Git相关
git:latest
github:latest
gitlab-plugin:latest
bitbucket:latest

# 构建工具
ant:latest
gradle:latest
maven-plugin:latest
nodejs:latest
python:latest

# Docker相关
docker-plugin:latest
docker-workflow:latest
kubernetes:latest

# 部署相关
deploy:latest
ansible:latest
ssh:latest
publish-over-ssh:latest

# 通知相关
email-ext:latest
slack:latest
dingtalk:latest
webhook-step:latest

# 代码质量
sonar:latest
checkstyle:latest
pmd:latest
findbugs:latest
jacoco:latest

# 安全相关
credentials:latest
role-strategy:latest
matrix-auth:latest

# 监控相关
monitoring:latest
prometheus:latest
build-metrics:latest

# 其他有用插件
timestamper:latest
ws-cleanup:latest
build-timeout:latest
throttle-concurrents:latest
EOF

    echo "插件列表创建完成，需要在Jenkins界面中安装"
}

# 主函数
main() {
    echo "开始部署Jenkins，这场戏就要开始了"
    
    check_environment
    create_jenkins_config
    install_plugins
    initialize_jenkins
    
    echo "Jenkins部署完成！现在您就是CI/CD界的导演了"
    echo ""
    echo "下一步操作："
    echo "1. 访问Jenkins界面完成初始设置"
    echo "2. 安装推荐插件"
    echo "3. 创建管理员用户"
    echo "4. 配置系统设置"
}

main "$@"
```

## Pipeline流水线设计

### 声明式Pipeline模板
现代Jenkins都用声明式Pipeline，清晰明了：

```groovy
// Jenkinsfile - 标准流水线模板
pipeline {
    agent {
        label 'docker' // 指定运行节点
    }
    
    // 环境变量
    environment {
        // Docker镜像仓库
        DOCKER_REGISTRY = 'registry.company.com'
        DOCKER_REPO = 'myapp'
        
        // 应用配置
        APP_NAME = 'my-application'
        APP_VERSION = "${BUILD_NUMBER}"
        
        // 环境配置
        DEV_SERVER = 'dev.company.com'
        STAGING_SERVER = 'staging.company.com'
        PROD_SERVER = 'prod.company.com'
        
        // 通知配置
        SLACK_CHANNEL = '#ci-cd'
        EMAIL_RECIPIENTS = 'ops@company.com'
    }
    
    // 构建参数
    parameters {
        choice(
            name: 'DEPLOY_ENV',
            choices: ['dev', 'staging', 'prod'],
            description: '部署环境选择'
        )
        booleanParam(
            name: 'SKIP_TESTS',
            defaultValue: false,
            description: '是否跳过测试'
        )
        string(
            name: 'BRANCH',
            defaultValue: 'main',
            description: '代码分支'
        )
    }
    
    // 构建触发器
    triggers {
        // 定时构建
        cron('H 2 * * *')  // 每天凌晨2点
        
        // Git提交触发
        pollSCM('H/5 * * * *')  // 每5分钟检查一次
    }
    
    // 构建选项
    options {
        // 构建超时
        timeout(time: 1, unit: 'HOURS')
        
        // 保留构建历史
        buildDiscarder(logRotator(
            numToKeepStr: '10',
            daysToKeepStr: '30'
        ))
        
        // 禁用并发构建
        disableConcurrentBuilds()
        
        // 时间戳
        timestamps()
        
        // 构建后清理工作空间
        skipDefaultCheckout(false)
    }
    
    stages {
        stage('环境准备') {
            steps {
                script {
                    echo "开始构建 ${APP_NAME} 版本 ${APP_VERSION}"
                    echo "目标环境: ${params.DEPLOY_ENV}"
                    
                    // 设置构建描述
                    currentBuild.description = "部署到 ${params.DEPLOY_ENV}"
                    
                    // 清理工作空间
                    cleanWs()
                }
            }
        }
        
        stage('代码检出') {
            steps {
                // Git检出
                checkout([
                    $class: 'GitSCM',
                    branches: [[name: "*/${params.BRANCH}"]],
                    userRemoteConfigs: [[
                        url: 'https://github.com/company/myapp.git',
                        credentialsId: 'github-credentials'
                    ]]
                ])
                
                script {
                    // 获取Git信息
                    env.GIT_COMMIT = sh(
                        script: 'git rev-parse HEAD',
                        returnStdout: true
                    ).trim()
                    
                    env.GIT_AUTHOR = sh(
                        script: 'git log -1 --pretty=format:"%an"',
                        returnStdout: true
                    ).trim()
                }
            }
        }
        
        stage('代码扫描') {
            parallel {
                stage('语法检查') {
                    steps {
                        sh '''
                            echo "执行语法检查"
                            # 这里放置语法检查命令
                            find . -name "*.py" -exec python -m py_compile {} \\;
                        '''
                    }
                }
                
                stage('安全扫描') {
                    steps {
                        sh '''
                            echo "执行安全扫描"
                            # 这里放置安全扫描命令
                            # bandit -r . -f json -o security-report.json
                        '''
                    }
                }
                
                stage('代码质量') {
                    steps {
                        sh '''
                            echo "执行代码质量检查"
                            # SonarQube扫描
                            # sonar-scanner \\
                            #   -Dsonar.projectKey=${APP_NAME} \\
                            #   -Dsonar.host.url=http://sonarqube:9000
                        '''
                    }
                }
            }
        }
        
        stage('单元测试') {
            when {
                not { params.SKIP_TESTS }
            }
            steps {
                sh '''
                    echo "执行单元测试"
                    # 安装依赖
                    pip install -r requirements.txt
                    pip install pytest pytest-cov
                    
                    # 运行测试
                    pytest --cov=. --cov-report=xml --cov-report=html
                '''
            }
            post {
                always {
                    // 发布测试报告
                    publishHTML([
                        allowMissing: false,
                        alwaysLinkToLastBuild: true,
                        keepAll: true,
                        reportDir: 'htmlcov',
                        reportFiles: 'index.html',
                        reportName: '测试覆盖率报告'
                    ])
                }
            }
        }
        
        stage('构建应用') {
            steps {
                script {
                    // 构建Docker镜像
                    def dockerImage = docker.build(
                        "${DOCKER_REGISTRY}/${DOCKER_REPO}:${APP_VERSION}",
                        "."
                    )
                    
                    // 推送镜像
                    docker.withRegistry("https://${DOCKER_REGISTRY}", 'docker-registry-credentials') {
                        dockerImage.push()
                        dockerImage.push('latest')
                    }
                    
                    // 清理本地镜像
                    sh "docker rmi ${DOCKER_REGISTRY}/${DOCKER_REPO}:${APP_VERSION} || true"
                }
            }
        }
        
        stage('部署应用') {
            steps {
                script {
                    def deployServer = ''
                    switch(params.DEPLOY_ENV) {
                        case 'dev':
                            deployServer = env.DEV_SERVER
                            break
                        case 'staging':
                            deployServer = env.STAGING_SERVER
                            break
                        case 'prod':
                            deployServer = env.PROD_SERVER
                            break
                    }
                    
                    // 使用Ansible部署
                    ansiblePlaybook(
                        playbook: 'ansible/deploy.yml',
                        inventory: "ansible/inventories/${params.DEPLOY_ENV}/hosts",
                        credentialsId: 'ansible-ssh-key',
                        extraVars: [
                            app_version: env.APP_VERSION,
                            docker_image: "${DOCKER_REGISTRY}/${DOCKER_REPO}:${APP_VERSION}",
                            deploy_server: deployServer
                        ]
                    )
                }
            }
        }
        
        stage('健康检查') {
            steps {
                script {
                    def healthCheckUrl = "https://${params.DEPLOY_ENV}.company.com/health"
                    
                    // 等待服务启动
                    sleep(time: 30, unit: 'SECONDS')
                    
                    // 健康检查
                    retry(5) {
                        sh """
                            curl -f ${healthCheckUrl} || exit 1
                        """
                    }
                    
                    echo "应用部署成功，健康检查通过"
                }
            }
        }
        
        stage('性能测试') {
            when {
                anyOf {
                    environment name: 'DEPLOY_ENV', value: 'staging'
                    environment name: 'DEPLOY_ENV', value: 'prod'
                }
            }
            steps {
                sh '''
                    echo "执行性能测试"
                    # 使用JMeter或其他工具进行性能测试
                    # jmeter -n -t performance-test.jmx -l results.jtl
                '''
            }
        }
    }
    
    post {
        always {
            // 清理工作空间
            cleanWs()
            
            // 归档构建产物
            archiveArtifacts artifacts: '**/*.log', allowEmptyArchive: true
        }
        
        success {
            script {
                // 发送成功通知
                slackSend(
                    channel: env.SLACK_CHANNEL,
                    color: 'good',
                    message: """
                        ✅ 构建成功！
                        项目: ${APP_NAME}
                        版本: ${APP_VERSION}
                        环境: ${params.DEPLOY_ENV}
                        提交: ${env.GIT_COMMIT[0..7]}
                        作者: ${env.GIT_AUTHOR}
                    """
                )
                
                // 发送邮件通知
                emailext(
                    to: env.EMAIL_RECIPIENTS,
                    subject: "✅ ${APP_NAME} 部署成功 - ${params.DEPLOY_ENV}",
                    body: """
                        应用部署成功！
                        
                        项目: ${APP_NAME}
                        版本: ${APP_VERSION}
                        环境: ${params.DEPLOY_ENV}
                        访问地址: https://${params.DEPLOY_ENV}.company.com
                    """
                )
            }
        }
        
        failure {
            script {
                // 发送失败通知
                slackSend(
                    channel: env.SLACK_CHANNEL,
                    color: 'danger',
                    message: """
                        ❌ 构建失败！
                        项目: ${APP_NAME}
                        版本: ${APP_VERSION}
                        环境: ${params.DEPLOY_ENV}
                        错误阶段: ${env.STAGE_NAME}
                    """
                )
                
                emailext(
                    to: env.EMAIL_RECIPIENTS,
                    subject: "❌ ${APP_NAME} 部署失败 - ${params.DEPLOY_ENV}",
                    body: """
                        应用部署失败！
                        
                        项目: ${APP_NAME}
                        版本: ${APP_VERSION}
                        环境: ${params.DEPLOY_ENV}
                        失败阶段: ${env.STAGE_NAME}
                        
                        请检查构建日志：${BUILD_URL}
                    """
                )
            }
        }
        
        unstable {
            script {
                slackSend(
                    channel: env.SLACK_CHANNEL,
                    color: 'warning',
                    message: "⚠️ 构建不稳定: ${APP_NAME} - ${params.DEPLOY_ENV}"
                )
            }
        }
    }
}
```

### 多分支Pipeline配置

```groovy
// Jenkinsfile.multibranch - 多分支流水线
pipeline {
    agent any
    
    environment {
        // 根据分支设置环境
        DEPLOY_ENV = "${env.BRANCH_NAME == 'main' ? 'prod' : (env.BRANCH_NAME == 'develop' ? 'staging' : 'dev')}"
        IMAGE_TAG = "${env.BRANCH_NAME}-${BUILD_NUMBER}"
    }
    
    stages {
        stage('分支策略检查') {
            steps {
                script {
                    echo "当前分支: ${env.BRANCH_NAME}"
                    echo "部署环境: ${env.DEPLOY_ENV}"
                    
                    // 分支保护策略
                    if (env.BRANCH_NAME == 'main') {
                        echo "主分支构建，执行完整流程"
                    } else if (env.BRANCH_NAME == 'develop') {
                        echo "开发分支构建，跳过生产部署"
                    } else if (env.BRANCH_NAME.startsWith('feature/')) {
                        echo "功能分支构建，只执行测试"
                    } else if (env.BRANCH_NAME.startsWith('hotfix/')) {
                        echo "热修复分支构建，快速通道"
                    }
                }
            }
        }
        
        stage('代码检出') {
            steps {
                checkout scm
            }
        }
        
        stage('构建测试') {
            parallel {
                stage('单元测试') {
                    when {
                        not { branch 'hotfix/*' }
                    }
                    steps {
                        sh 'make test'
                    }
                }
                
                stage('集成测试') {
                    when {
                        anyOf {
                            branch 'main'
                            branch 'develop'
                        }
                    }
                    steps {
                        sh 'make integration-test'
                    }
                }
                
                stage('代码扫描') {
                    when {
                        anyOf {
                            branch 'main'
                            branch 'develop'
                            branch 'feature/*'
                        }
                    }
                    steps {
                        sh 'make code-scan'
                    }
                }
            }
        }
        
        stage('构建镜像') {
            when {
                anyOf {
                    branch 'main'
                    branch 'develop'
                    branch 'hotfix/*'
                }
            }
            steps {
                script {
                    def image = docker.build("myapp:${IMAGE_TAG}")
                    docker.withRegistry('https://registry.company.com', 'docker-credentials') {
                        image.push()
                    }
                }
            }
        }
        
        stage('部署') {
            when {
                anyOf {
                    branch 'main'
                    branch 'develop'
                }
            }
            steps {
                script {
                    if (env.BRANCH_NAME == 'main') {
                        // 生产环境需要人工确认
                        input message: '确认部署到生产环境？', ok: '部署'
                    }
                    
                    sh """
                        ansible-playbook deploy.yml \\
                            -e env=${DEPLOY_ENV} \\
                            -e image_tag=${IMAGE_TAG}
                    """
                }
            }
        }
    }
    
    post {
        always {
            // 清理工作空间
            cleanWs()
        }
        
        success {
            script {
                if (env.BRANCH_NAME == 'main') {
                    // 生产部署成功，创建Git标签
                    sh """
                        git tag -a v${BUILD_NUMBER} -m "Release version ${BUILD_NUMBER}"
                        git push origin v${BUILD_NUMBER}
                    """
                }
            }
        }
    }
}
```

## 高级功能配置

### 分布式构建配置

```bash
#!/bin/bash
# Jenkins代理节点配置脚本

setup_jenkins_agent() {
    echo "配置Jenkins代理节点，就像组建演出团队"
    
    local agent_name=${1:-"agent-$(hostname)"}
    local jenkins_master=${2:-"jenkins.company.com"}
    local agent_port=${3:-"50000"}
    
    # 创建Jenkins用户
    create_jenkins_user() {
        echo "创建Jenkins用户"
        
        if ! id jenkins &>/dev/null; then
            useradd -m -s /bin/bash jenkins
            usermod -aG docker jenkins
            usermod -aG wheel jenkins  # CentOS
            # usermod -aG sudo jenkins  # Ubuntu
        fi
        
        # 设置SSH密钥
        sudo -u jenkins mkdir -p /home/jenkins/.ssh
        sudo -u jenkins ssh-keygen -t rsa -b 4096 -f /home/jenkins/.ssh/id_rsa -N ""
        
        echo "Jenkins用户创建完成"
        echo "公钥内容："
        cat /home/jenkins/.ssh/id_rsa.pub
    }
    
    # 安装依赖软件
    install_dependencies() {
        echo "安装构建依赖"
        
        # 检测系统类型
        if [ -f /etc/redhat-release ]; then
            # CentOS/RHEL
            yum update -y
            yum install -y java-11-openjdk git wget curl unzip
            
            # 安装Docker
            yum install -y yum-utils
            yum-config-manager --add-repo https://download.docker.com/linux/centos/docker-ce.repo
            yum install -y docker-ce docker-ce-cli containerd.io
            systemctl enable docker
            systemctl start docker
            
        elif [ -f /etc/debian_version ]; then
            # Ubuntu/Debian
            apt update
            apt install -y openjdk-11-jdk git wget curl unzip
            
            # 安装Docker
            curl -fsSL https://download.docker.com/linux/ubuntu/gpg | apt-key add -
            add-apt-repository "deb [arch=amd64] https://download.docker.com/linux/ubuntu $(lsb_release -cs) stable"
            apt update
            apt install -y docker-ce docker-ce-cli containerd.io
            systemctl enable docker
            systemctl start docker
        fi
        
        # 安装构建工具
        install_build_tools
    }
    
    # 安装构建工具
    install_build_tools() {
        echo "安装构建工具链"
        
        # Node.js
        curl -fsSL https://deb.nodesource.com/setup_16.x | bash -
        apt install -y nodejs  # Ubuntu
        # yum install -y nodejs npm  # CentOS
        
        # Python
        if command -v python3 &> /dev/null; then
            python3 -m pip install --upgrade pip
            pip3 install virtualenv pytest flake8 bandit
        fi
        
        # Maven
        wget https://archive.apache.org/dist/maven/maven-3/3.8.6/binaries/apache-maven-3.8.6-bin.tar.gz
        tar -xzf apache-maven-3.8.6-bin.tar.gz -C /opt/
        ln -sf /opt/apache-maven-3.8.6/bin/mvn /usr/local/bin/mvn
        
        # Gradle
        wget https://services.gradle.org/distributions/gradle-7.5-bin.zip
        unzip gradle-7.5-bin.zip -d /opt/
        ln -sf /opt/gradle-7.5/bin/gradle /usr/local/bin/gradle
        
        # kubectl
        curl -LO "https://dl.k8s.io/release/$(curl -L -s https://dl.k8s.io/release/stable.txt)/bin/linux/amd64/kubectl"
        chmod +x kubectl
        mv kubectl /usr/local/bin/
        
        # Helm
        curl https://raw.githubusercontent.com/helm/helm/main/scripts/get-helm-3 | bash
        
        echo "构建工具安装完成"
    }
    
    # 配置代理服务
    setup_agent_service() {
        echo "配置Jenkins代理服务"
        
        # 下载agent.jar
        sudo -u jenkins wget -O /home/jenkins/agent.jar \
            "http://${jenkins_master}:8080/jnlpJars/agent.jar"
        
        # 创建systemd服务
        cat > /etc/systemd/system/jenkins-agent.service << EOF
[Unit]
Description=Jenkins Agent
After=network.target

[Service]
Type=simple
User=jenkins
WorkingDirectory=/home/jenkins
ExecStart=/usr/bin/java -jar agent.jar -jnlpUrl http://${jenkins_master}:8080/computer/${agent_name}/slave-agent.jnlp -secret \${JENKINS_SECRET} -workDir /home/jenkins/workspace
Restart=always
RestartSec=10
Environment=JENKINS_SECRET=your-secret-here

[Install]
WantedBy=multi-user.target
EOF
        
        # 创建启动脚本
        cat > /home/jenkins/start-agent.sh << 'EOF'
#!/bin/bash
# Jenkins代理启动脚本

JENKINS_MASTER=${JENKINS_MASTER:-"jenkins.company.com"}
AGENT_NAME=${AGENT_NAME:-"$(hostname)"}
AGENT_SECRET=${AGENT_SECRET:-"your-secret-here"}

java -jar agent.jar \
    -jnlpUrl "http://${JENKINS_MASTER}:8080/computer/${AGENT_NAME}/slave-agent.jnlp" \
    -secret "${AGENT_SECRET}" \
    -workDir "/home/jenkins/workspace"
EOF
        
        chmod +x /home/jenkins/start-agent.sh
        chown jenkins:jenkins /home/jenkins/start-agent.sh
        
        echo "Jenkins代理服务配置完成"
        echo "请在Jenkins主节点添加此代理，然后更新secret并启动服务："
        echo "systemctl enable jenkins-agent"
        echo "systemctl start jenkins-agent"
    }
    
    # 主函数
    create_jenkins_user
    install_dependencies
    setup_agent_service
    
    echo "Jenkins代理节点配置完成！"
    echo "代理名称: $agent_name"
    echo "请在Jenkins主节点配置此代理"
}

# Docker代理配置
setup_docker_agent() {
    echo "配置Docker代理节点"
    
    cat > docker-compose.agent.yml << 'EOF'
version: '3.8'

services:
  jenkins-agent-1:
    image: jenkins/inbound-agent:latest
    container_name: jenkins-agent-1
    restart: unless-stopped
    environment:
      - JENKINS_URL=http://jenkins-master:8080
      - JENKINS_SECRET=${JENKINS_SECRET}
      - JENKINS_AGENT_NAME=docker-agent-1
      - JENKINS_AGENT_WORKDIR=/home/jenkins/agent
    volumes:
      - jenkins_agent_workdir:/home/jenkins/agent
      - /var/run/docker.sock:/var/run/docker.sock
    networks:
      - jenkins-network
      
  jenkins-agent-2:
    image: jenkins/inbound-agent:latest
    container_name: jenkins-agent-2
    restart: unless-stopped
    environment:
      - JENKINS_URL=http://jenkins-master:8080
      - JENKINS_SECRET=${JENKINS_SECRET}
      - JENKINS_AGENT_NAME=docker-agent-2
      - JENKINS_AGENT_WORKDIR=/home/jenkins/agent
    volumes:
      - jenkins_agent_workdir2:/home/jenkins/agent
      - /var/run/docker.sock:/var/run/docker.sock
    networks:
      - jenkins-network

volumes:
  jenkins_agent_workdir:
  jenkins_agent_workdir2:

networks:
  jenkins-network:
    external: true
EOF

    echo "Docker代理配置完成"
    echo "使用 docker-compose -f docker-compose.agent.yml up -d 启动"
}

# Kubernetes代理配置
setup_k8s_agent() {
    echo "配置Kubernetes代理节点"
    
    cat > jenkins-agent-k8s.yaml << 'EOF'
apiVersion: v1
kind: ConfigMap
metadata:
  name: jenkins-agent-config
  namespace: jenkins
data:
  JENKINS_URL: "http://jenkins-master.jenkins.svc.cluster.local:8080"

---
apiVersion: apps/v1
kind: Deployment
metadata:
  name: jenkins-agent
  namespace: jenkins
spec:
  replicas: 2
  selector:
    matchLabels:
      app: jenkins-agent
  template:
    metadata:
      labels:
        app: jenkins-agent
    spec:
      containers:
      - name: jenkins-agent
        image: jenkins/inbound-agent:latest
        env:
        - name: JENKINS_URL
          valueFrom:
            configMapKeyRef:
              name: jenkins-agent-config
              key: JENKINS_URL
        - name: JENKINS_SECRET
          valueFrom:
            secretKeyRef:
              name: jenkins-secrets
              key: agent-secret
        - name: JENKINS_AGENT_NAME
          valueFrom:
            fieldRef:
              fieldPath: metadata.name
        - name: JENKINS_AGENT_WORKDIR
          value: "/home/jenkins/agent"
        volumeMounts:
        - name: workspace
          mountPath: /home/jenkins/agent
        - name: docker-sock
          mountPath: /var/run/docker.sock
      volumes:
      - name: workspace
        emptyDir: {}
      - name: docker-sock
        hostPath:
          path: /var/run/docker.sock
          type: Socket

---
apiVersion: v1
kind: Secret
metadata:
  name: jenkins-secrets
  namespace: jenkins
type: Opaque
data:
  agent-secret: eW91ci1zZWNyZXQtaGVyZQ==  # base64编码的secret
EOF

    echo "Kubernetes代理配置完成"
    echo "使用 kubectl apply -f jenkins-agent-k8s.yaml 部署"
}

# 使用示例
case "$1" in
    "setup")
        setup_jenkins_agent "$2" "$3" "$4"
        ;;
    "docker")
        setup_docker_agent
        ;;
    "k8s")
        setup_k8s_agent
        ;;
    *)
        echo "用法: $0 {setup|docker|k8s} [agent_name] [jenkins_master] [port]"
        echo "setup: 配置物理/虚拟机代理"
        echo "docker: 配置Docker代理"
        echo "k8s: 配置Kubernetes代理"
        ;;
esac
```

### 监控与告警配置

```bash
#!/bin/bash
# Jenkins监控配置脚本

setup_monitoring() {
    echo "配置Jenkins监控，就像给剧场装监控设备"
    
    # Prometheus监控配置
    setup_prometheus_monitoring() {
        echo "配置Prometheus监控"
        
        # 创建监控目录
        mkdir -p monitoring/{prometheus,grafana,alertmanager}
        
        # Prometheus配置
        cat > monitoring/prometheus/prometheus.yml << 'EOF'
global:
  scrape_interval: 15s
  evaluation_interval: 15s

rule_files:
  - "jenkins_rules.yml"

alerting:
  alertmanagers:
    - static_configs:
        - targets:
          - alertmanager:9093

scrape_configs:
  - job_name: 'jenkins'
    static_configs:
      - targets: ['jenkins:8080']
    metrics_path: '/prometheus'
    
  - job_name: 'node-exporter'
    static_configs:
      - targets: ['node-exporter:9100']
      
  - job_name: 'docker'
    static_configs:
      - targets: ['docker-exporter:9323']
EOF

        # Jenkins告警规则
        cat > monitoring/prometheus/jenkins_rules.yml << 'EOF'
groups:
  - name: jenkins
    rules:
      - alert: JenkinsDown
        expr: up{job="jenkins"} == 0
        for: 1m
        labels:
          severity: critical
        annotations:
          summary: "Jenkins服务不可用"
          description: "Jenkins服务已停止运行超过1分钟"
          
      - alert: JenkinsHighCPU
        expr: rate(jenkins_executor_in_use[5m]) > 0.8
        for: 5m
        labels:
          severity: warning
        annotations:
          summary: "Jenkins执行器使用率过高"
          description: "Jenkins执行器使用率超过80%"
          
      - alert: JenkinsQueueHigh
        expr: jenkins_queue_size_value > 10
        for: 2m
        labels:
          severity: warning
        annotations:
          summary: "Jenkins构建队列过长"
          description: "Jenkins构建队列长度超过10个任务"
          
      - alert: JenkinsBuildFailureRate
        expr: rate(jenkins_builds_failed_build_count[10m]) > 0.5
        for: 5m
        labels:
          severity: critical
        annotations:
          summary: "Jenkins构建失败率过高"
          description: "Jenkins构建失败率超过50%"
EOF
        
        echo "Prometheus配置完成"
    }
    
    # Grafana仪表板配置
    setup_grafana_dashboard() {
        echo "配置Grafana仪表板"
        
        cat > monitoring/grafana/jenkins-dashboard.json << 'EOF'
{
  "dashboard": {
    "id": null,
    "title": "Jenkins监控仪表板",
    "tags": ["jenkins"],
    "timezone": "browser",
    "panels": [
      {
        "id": 1,
        "title": "Jenkins状态",
        "type": "stat",
        "targets": [
          {
            "expr": "up{job=\"jenkins\"}",
            "legendFormat": "Jenkins状态"
          }
        ],
        "fieldConfig": {
          "defaults": {
            "mappings": [
              {
                "options": {
                  "0": {
                    "text": "离线",
                    "color": "red"
                  },
                  "1": {
                    "text": "在线",
                    "color": "green"
                  }
                },
                "type": "value"
              }
            ]
          }
        }
      },
      {
        "id": 2,
        "title": "构建队列长度",
        "type": "graph",
        "targets": [
          {
            "expr": "jenkins_queue_size_value",
            "legendFormat": "队列长度"
          }
        ]
      },
      {
        "id": 3,
        "title": "执行器使用情况",
        "type": "graph",
        "targets": [
          {
            "expr": "jenkins_executor_in_use",
            "legendFormat": "使用中"
          },
          {
            "expr": "jenkins_executor_free",
            "legendFormat": "空闲"
          }
        ]
      },
      {
        "id": 4,
        "title": "构建成功率",
        "type": "graph",
        "targets": [
          {
            "expr": "rate(jenkins_builds_success_build_count[5m])",
            "legendFormat": "成功"
          },
          {
            "expr": "rate(jenkins_builds_failed_build_count[5m])",
            "legendFormat": "失败"
          }
        ]
      }
    ],
    "time": {
      "from": "now-1h",
      "to": "now"
    },
    "refresh": "5s"
  }
}
EOF

        echo "Grafana仪表板配置完成"
    }
    
    # Docker Compose监控栈
    setup_monitoring_stack() {
        echo "配置监控栈"
        
        cat > monitoring/docker-compose.monitoring.yml << 'EOF'
version: '3.8'

services:
  prometheus:
    image: prom/prometheus:latest
    container_name: prometheus
    restart: unless-stopped
    ports:
      - "9090:9090"
    volumes:
      - ./prometheus:/etc/prometheus
      - prometheus_data:/prometheus
    command:
      - '--config.file=/etc/prometheus/prometheus.yml'
      - '--storage.tsdb.path=/prometheus'
      - '--web.console.libraries=/etc/prometheus/console_libraries'
      - '--web.console.templates=/etc/prometheus/consoles'
      - '--storage.tsdb.retention.time=200h'
      - '--web.enable-lifecycle'
    networks:
      - monitoring
      
  grafana:
    image: grafana/grafana:latest
    container_name: grafana
    restart: unless-stopped
    ports:
      - "3000:3000"
    volumes:
      - grafana_data:/var/lib/grafana
      - ./grafana:/etc/grafana/provisioning
    environment:
      - GF_SECURITY_ADMIN_PASSWORD=admin123
      - GF_USERS_ALLOW_SIGN_UP=false
    networks:
      - monitoring
      
  alertmanager:
    image: prom/alertmanager:latest
    container_name: alertmanager
    restart: unless-stopped
    ports:
      - "9093:9093"
    volumes:
      - ./alertmanager:/etc/alertmanager
    networks:
      - monitoring
      
  node-exporter:
    image: prom/node-exporter:latest
    container_name: node-exporter
    restart: unless-stopped
    ports:
      - "9100:9100"
    volumes:
      - /proc:/host/proc:ro
      - /sys:/host/sys:ro
      - /:/rootfs:ro
    command:
      - '--path.procfs=/host/proc'
      - '--path.rootfs=/rootfs'
      - '--path.sysfs=/host/sys'
      - '--collector.filesystem.ignored-mount-points=^/(sys|proc|dev|host|etc)($$|/)'
    networks:
      - monitoring

volumes:
  prometheus_data:
  grafana_data:

networks:
  monitoring:
    driver: bridge
EOF

        echo "监控栈配置完成"
    }
    
    # 主函数
    setup_prometheus_monitoring
    setup_grafana_dashboard
    setup_monitoring_stack
    
    echo "Jenkins监控配置完成！"
    echo "启动命令：docker-compose -f monitoring/docker-compose.monitoring.yml up -d"
    echo "访问地址："
    echo "- Prometheus: http://localhost:9090"
    echo "- Grafana: http://localhost:3000 (admin/admin123)"
    echo "- Alertmanager: http://localhost:9093"
}

# 日志管理配置
setup_log_management() {
    echo "配置日志管理"
    
    cat > monitoring/docker-compose.logs.yml << 'EOF'
version: '3.8'

services:
  elasticsearch:
    image: docker.elastic.co/elasticsearch/elasticsearch:7.15.0
    container_name: elasticsearch
    restart: unless-stopped
    environment:
      - discovery.type=single-node
      - "ES_JAVA_OPTS=-Xms512m -Xmx512m"
    ports:
      - "9200:9200"
    volumes:
      - es_data:/usr/share/elasticsearch/data
    networks:
      - logging
      
  logstash:
    image: docker.elastic.co/logstash/logstash:7.15.0
    container_name: logstash
    restart: unless-stopped
    volumes:
      - ./logstash:/usr/share/logstash/pipeline
    ports:
      - "5044:5044"
    environment:
      - "LS_JAVA_OPTS=-Xmx256m -Xms256m"
    depends_on:
      - elasticsearch
    networks:
      - logging
      
  kibana:
    image: docker.elastic.co/kibana/kibana:7.15.0
    container_name: kibana
    restart: unless-stopped
    ports:
      - "5601:5601"
    environment:
      - ELASTICSEARCH_HOSTS=http://elasticsearch:9200
    depends_on:
      - elasticsearch
    networks:
      - logging

volumes:
  es_data:

networks:
  logging:
    driver: bridge
EOF

    # Logstash配置
    mkdir -p monitoring/logstash
    cat > monitoring/logstash/logstash.conf << 'EOF'
input {
  beats {
    port => 5044
  }
  
  file {
    path => "/var/log/jenkins/jenkins.log"
    start_position => "beginning"
    codec => "json"
  }
}

filter {
  if [fields][log_type] == "jenkins" {
    grok {
      match => { "message" => "%{TIMESTAMP_ISO8601:timestamp} %{LOGLEVEL:level} %{GREEDYDATA:message}" }
    }
    
    date {
      match => [ "timestamp", "yyyy-MM-dd HH:mm:ss.SSS" ]
    }
  }
}

output {
  elasticsearch {
    hosts => ["elasticsearch:9200"]
    index => "jenkins-logs-%{+YYYY.MM.dd}"
  }
  
  stdout {
    codec => rubydebug
  }
}
EOF

    echo "日志管理配置完成"
}

# 主函数
main() {
    case "$1" in
        "monitoring")
            setup_monitoring
            ;;
        "logs")
            setup_log_management
            ;;
        "all")
            setup_monitoring
            setup_log_management
            ;;
        *)
            echo "用法: $0 {monitoring|logs|all}"
            echo "monitoring: 配置Prometheus+Grafana监控"
            echo "logs: 配置ELK日志管理"
            echo "all: 配置完整监控和日志"
            ;;
    esac
}

main "$@"
```

---

> 这Jenkins就像相声演员一样，台上一分钟，台下十年功。配置好了Jenkins，CI/CD就像说相声一样行云流水。从代码提交到生产部署，整个过程自动化，就像一场精彩的连续剧，环环相扣，高潮迭起。

## 总结

1. **环境搭建**：Docker化部署，省心省力
2. **Pipeline设计**：声明式流水线，清晰明了  
3. **分布式构建**：多节点协作，效率翻倍
4. **高级功能**：监控告警，运维无忧
5. **最佳实践**：企业级配置，生产可用

掌握了这些技能，您就是CI/CD界的相声大师了！
