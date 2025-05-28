
为提升安全性，建议 Nezha Agent 使用 `nobody` 用户运行，避免以 root 权限执行。

## 步骤如下：

### 1. 修改文件权限：

```bash
chown -R nobody:nogroup /opt/nezha/
```

### 2. 编辑 systemd 服务文件：

```bash
nano /etc/systemd/system/nezha-agent.service
```

在 `[Service]` 段添加以下两行：

```
User=nobody
Group=nogroup
```

### 3. 重载并重启服务：

```bash
systemctl daemon-reload
systemctl restart nezha-agent.service
```

### 4. 检查运行状态：

```bash
ps -ef | grep nezha
```

确认进程所属用户为 `nobody`。

---

这样配置后，Nezha Agent 将在最小权限下运行，更加安全稳定。
