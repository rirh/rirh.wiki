# CI/CD平台与自动化流水线

## 传统发布 - 手工作坊

以前发布软件跟做手工似的，全靠人肉操作。程序员写完代码，扔给测试，测试完了扔给运维，运维半夜三更上线部署。一个发布流程走下来，跟过年似的，大家都紧张。

**传统发布的痛点：**
- 手工操作多，出错概率大
- 环境不一致，"我这里能跑"
- 发布周期长，反馈慢
- 回滚困难，一旦出问题就抓瞎

这套玩法在小项目还凑合，项目一大就扛不住了。

## CI/CD理念 - 自动化工厂

Continuous Integration（持续集成）+ Continuous Delivery/Deployment（持续交付/部署），就是把发布这件事变成自动化的流水线。

### 持续集成（CI）
代码一提交，自动构建、测试、检查。有问题立马知道，不用等到最后。

```yaml
CI流程:
  代码提交 → 自动构建 → 运行测试 → 代码检查 → 构建产物
```

**核心原则：**
- 频繁提交代码，小步快跑
- 自动化构建和测试
- 快速反馈，问题早发现
- 主干开发，减少合并冲突

### 持续交付（CD）
CI的基础上，再加上自动化部署到测试环境，随时可以发布到生产环境。

```yaml
CD流程:
  CI产物 → 自动部署测试环境 → 自动化测试 → 人工确认 → 发布生产
```

### 持续部署（CD²）
比持续交付更进一步，连发布到生产环境都自动化了。

```yaml
CD²流程:
  CI产物 → 自动部署测试 → 自动测试 → 自动发布生产 → 监控反馈
```

## Jenkins - 老牌劳模

Jenkins是CI/CD界的老大哥，功能强大，插件丰富，就是界面丑了点。

### 基础配置
```groovy
pipeline {
    agent any
    
    stages {
        stage('构建') {
            steps {
                sh 'mvn clean compile'
            }
        }
        
        stage('测试') {
            steps {
                sh 'mvn test'
            }
            post {
                always {
                    junit 'target/surefire-reports/*.xml'
                }
            }
        }
        
        stage('打包') {
            steps {
                sh 'mvn package'
                archiveArtifacts artifacts: 'target/*.jar'
            }
        }
        
        stage('部署') {
            when {
                branch 'main'
            }
            steps {
                sh './deploy.sh'
            }
        }
    }
    
    post {
        failure {
            emailext to: 'dev-team@company.com',
                     subject: '构建失败: ${env.JOB_NAME} - ${env.BUILD_NUMBER}',
                     body: '构建失败了，赶紧看看怎么回事'
        }
    }
}
```

### 高级特性
```yaml
并行构建:
  - 多个stage同时执行
  - 矩阵构建（多环境测试）
  - 分布式构建节点

安全管理:
  - 基于角色的权限控制
  - 凭据管理
  - 审计日志

插件生态:
  - Git/SVN集成
  - Docker支持
  - Kubernetes部署
  - 通知集成（钉钉、微信、邮件）
```

## GitLab CI - 一体化方案

GitLab CI直接集成在GitLab里，配置简单，界面美观。

### .gitlab-ci.yml配置
```yaml
# 定义阶段
stages:
  - build
  - test
  - deploy

# 全局变量
variables:
  DOCKER_DRIVER: overlay2
  MAVEN_OPTS: "-Dmaven.repo.local=/cache/maven.repository"

# 构建阶段
build:
  stage: build
  image: maven:3.8-openjdk-11
  script:
    - mvn clean compile
  artifacts:
    paths:
      - target/
    expire_in: 1 hour
  cache:
    paths:
      - /cache/maven.repository/

# 测试阶段
test:
  stage: test
  image: maven:3.8-openjdk-11
  script:
    - mvn test
  artifacts:
    reports:
      junit: target/surefire-reports/TEST-*.xml
  coverage: '/Code coverage: \d+\.\d+%/'

# 部署到测试环境
deploy-test:
  stage: deploy
  image: docker:latest
  services:
    - docker:dind
  script:
    - docker build -t $CI_REGISTRY_IMAGE:$CI_COMMIT_SHA .
    - docker push $CI_REGISTRY_IMAGE:$CI_COMMIT_SHA
    - kubectl set image deployment/app app=$CI_REGISTRY_IMAGE:$CI_COMMIT_SHA
  environment:
    name: test
    url: https://test.example.com
  only:
    - develop

# 部署到生产环境
deploy-prod:
  stage: deploy
  script:
    - kubectl set image deployment/app app=$CI_REGISTRY_IMAGE:$CI_COMMIT_SHA
  environment:
    name: production
    url: https://example.com
  when: manual  # 手动触发
  only:
    - main
```

### Runner配置
```bash
# 注册Runner
gitlab-runner register \
  --url "https://gitlab.example.com/" \
  --registration-token "your-token" \
  --description "docker-runner" \
  --executor "docker" \
  --docker-image "alpine:latest"

# Kubernetes Runner
helm install gitlab-runner gitlab/gitlab-runner \
  --set gitlabUrl=https://gitlab.example.com/ \
  --set runnerRegistrationToken=your-token \
  --set rbac.create=true
```

## GitHub Actions - 新贵

GitHub Actions是GitHub的CI/CD服务，配置灵活，生态丰富。

### 工作流配置
```yaml
name: CI/CD Pipeline

on:
  push:
    branches: [ main, develop ]
  pull_request:
    branches: [ main ]

env:
  REGISTRY: ghcr.io
  IMAGE_NAME: ${{ github.repository }}

jobs:
  # 构建和测试
  build-and-test:
    runs-on: ubuntu-latest
    
    steps:
    - uses: actions/checkout@v3
    
    - name: 设置Java环境
      uses: actions/setup-java@v3
      with:
        java-version: '11'
        distribution: 'temurin'
        
    - name: 缓存Maven依赖
      uses: actions/cache@v3
      with:
        path: ~/.m2
        key: ${{ runner.os }}-m2-${{ hashFiles('**/pom.xml') }}
        
    - name: 运行测试
      run: mvn clean test
      
    - name: 构建应用
      run: mvn package -DskipTests
      
    - name: 上传构建产物
      uses: actions/upload-artifact@v3
      with:
        name: jar-artifact
        path: target/*.jar

  # 安全扫描
  security-scan:
    runs-on: ubuntu-latest
    needs: build-and-test
    
    steps:
    - uses: actions/checkout@v3
    
    - name: 代码安全扫描
      uses: github/super-linter@v4
      env:
        DEFAULT_BRANCH: main
        GITHUB_TOKEN: ${{ secrets.GITHUB_TOKEN }}

  # 构建Docker镜像
  build-image:
    runs-on: ubuntu-latest
    needs: [build-and-test, security-scan]
    
    steps:
    - uses: actions/checkout@v3
    
    - name: 下载构建产物
      uses: actions/download-artifact@v3
      with:
        name: jar-artifact
        path: target/
        
    - name: 登录Container Registry
      uses: docker/login-action@v2
      with:
        registry: ${{ env.REGISTRY }}
        username: ${{ github.actor }}
        password: ${{ secrets.GITHUB_TOKEN }}
        
    - name: 构建并推送镜像
      uses: docker/build-push-action@v4
      with:
        context: .
        push: true
        tags: ${{ env.REGISTRY }}/${{ env.IMAGE_NAME }}:${{ github.sha }}

  # 部署到测试环境
  deploy-test:
    runs-on: ubuntu-latest
    needs: build-image
    if: github.ref == 'refs/heads/develop'
    environment: test
    
    steps:
    - name: 部署到测试环境
      run: |
        echo "部署到测试环境: ${{ env.REGISTRY }}/${{ env.IMAGE_NAME }}:${{ github.sha }}"
        # kubectl set image deployment/app app=${{ env.REGISTRY }}/${{ env.IMAGE_NAME }}:${{ github.sha }}

  # 部署到生产环境
  deploy-prod:
    runs-on: ubuntu-latest
    needs: build-image
    if: github.ref == 'refs/heads/main'
    environment: production
    
    steps:
    - name: 部署到生产环境
      run: |
        echo "部署到生产环境: ${{ env.REGISTRY }}/${{ env.IMAGE_NAME }}:${{ github.sha }}"
        # kubectl set image deployment/app app=${{ env.REGISTRY }}/${{ env.IMAGE_NAME }}:${{ github.sha }}
```

## Argo CD - GitOps先锋

Argo CD是GitOps模式的代表，把Git仓库当作应用配置的唯一真实来源。

### GitOps原理
```yaml
GitOps流程:
  代码变更 → Git仓库 → Argo CD监听 → 自动部署 → 状态同步
```

### 应用配置
```yaml
# application.yaml
apiVersion: argoproj.io/v1alpha1
kind: Application
metadata:
  name: my-app
  namespace: argocd
spec:
  project: default
  source:
    repoURL: https://github.com/example/k8s-manifests
    targetRevision: HEAD
    path: apps/my-app
  destination:
    server: https://kubernetes.default.svc
    namespace: default
  syncPolicy:
    automated:
      prune: true
      selfHeal: true
    syncOptions:
    - CreateNamespace=true
```

### Helm支持
```yaml
# helm应用
source:
  repoURL: https://charts.helm.sh/stable
  chart: nginx-ingress
  targetRevision: 1.40.2
  helm:
    parameters:
    - name: controller.service.type
      value: LoadBalancer
    - name: controller.service.loadBalancerIP
      value: "192.168.1.100"
```

## 流水线最佳实践

### 1. 构建优化
```bash
# 多阶段Docker构建
FROM maven:3.8-openjdk-11 AS builder
WORKDIR /app
COPY pom.xml .
RUN mvn dependency:go-offline -B
COPY src ./src
RUN mvn package -DskipTests

FROM openjdk:11-jre-slim
COPY --from=builder /app/target/*.jar app.jar
ENTRYPOINT ["java", "-jar", "/app.jar"]

# 构建缓存优化
- name: 缓存Docker层
  uses: actions/cache@v3
  with:
    path: /tmp/.buildx-cache
    key: ${{ runner.os }}-buildx-${{ github.sha }}
    restore-keys: |
      ${{ runner.os }}-buildx-
```

### 2. 测试策略
```yaml
测试金字塔:
  单元测试: 70% (快速, 大量)
  集成测试: 20% (中等速度, 关键路径)
  端到端测试: 10% (慢速, 核心场景)

并行测试:
  - 按模块分组并行执行
  - 使用测试数据库隔离
  - 快速失败策略
```

### 3. 部署策略
```yaml
# 蓝绿部署
blue-green:
  步骤:
    1. 部署新版本到绿环境
    2. 健康检查通过
    3. 切换流量到绿环境
    4. 保留蓝环境用于回滚

# 金丝雀部署
canary:
  步骤:
    1. 部署新版本到小部分实例
    2. 监控关键指标
    3. 逐步增加新版本比例
    4. 异常时自动回滚

# 滚动更新
rolling:
  步骤:
    1. 逐个替换实例
    2. 确保服务可用性
    3. 健康检查失败时停止
```

### 4. 安全集成
```yaml
安全检查点:
  代码扫描:
    - SAST (静态代码分析)
    - 依赖漏洞扫描
    - 代码质量检查
    
  镜像扫描:
    - 基础镜像漏洞检查
    - 敏感信息检测
    - 签名验证
    
  运行时安全:
    - 准入控制
    - 网络策略
    - RBAC权限
```

## 监控和可观测性

### 流水线监控
```yaml
关键指标:
  构建成功率: 95%+ 
  构建时间: <10分钟
  部署频率: 每天多次
  失败恢复时间: <1小时

监控工具:
  - Jenkins插件: Build Monitor
  - GitLab: CI/CD Analytics
  - Grafana: Pipeline Dashboard
```

### 告警策略
```yaml
告警级别:
  Critical: 生产环境部署失败
  Warning: 测试环境构建失败
  Info: 代码质量下降

通知渠道:
  - 钉钉/企业微信群
  - 邮件通知
  - 短信报警（紧急情况）
```

## 故障处理和回滚

### 快速回滚
```bash
# Kubernetes回滚
kubectl rollout undo deployment/my-app

# 指定版本回滚
kubectl rollout undo deployment/my-app --to-revision=2

# 检查回滚状态
kubectl rollout status deployment/my-app
```

### 故障定位
```yaml
排查步骤:
  1. 检查流水线日志
  2. 验证部署配置
  3. 查看应用健康状态
  4. 分析监控指标
  5. 检查依赖服务

常见问题:
  - 环境配置不一致
  - 依赖服务不可用
  - 资源限制问题
  - 网络连接异常
```

## 总结

CI/CD不是简单的工具，而是一套完整的软件交付理念和实践。

**核心价值：**
- 提高交付效率和质量
- 减少人为错误
- 快速反馈和修复
- 降低发布风险

**实施要点：**
- 从简单开始，逐步完善
- 自动化测试是基础
- 监控和反馈很重要
- 团队协作是关键

记住：**工具是手段，不是目的。好的CI/CD应该让开发更专注于业务逻辑，让运维更专注于系统优化。**

最终目标是实现快速、安全、可靠的软件交付，让技术真正为业务服务。
