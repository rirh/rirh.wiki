<h3>1. 安装（macOS）</h3>
<pre><code class="language-bash">brew install wrk
</code></pre>
<hr>
<h3>2. GET 请求压测 nm.h06i.com</h3>
<pre><code class="language-bash">wrk -t4 -c100 -d60s https://nm.h06i.com
</code></pre>
<p>参数解释：</p>
<ul>
<li>
<p><code inline="">-t4</code>：4 个线程</p>
</li>
<li>
<p><code inline="">-c100</code>：100 并发连接</p>
</li>
<li>
<p><code inline="">-d60s</code>：压测 60 秒</p>
</li>
</ul>
<hr>
<h3>3. POST 请求压测接口（例：登录）</h3>
<h4>编写 POST 脚本 <code inline="">post.lua</code></h4>
<pre><code class="language-lua">wrk.method = "POST"
wrk.body = '{"username":"test","password":"123456"}'
wrk.headers["Content-Type"] = "application/json"
</code></pre>
<p>保存为 <code inline="">post.lua</code></p>
<h4>执行 POST 压测</h4>
<pre><code class="language-bash">wrk -t4 -c100 -d60s -s post.lua https://nm.h06i.com/api/login
</code></pre>
<hr>
<h3>4. 增大文件句柄限制（避免连接失败）</h3>
<pre><code class="language-bash">ulimit -n 100000
</code></pre>
<hr>
<h3>5. 查看压测结果（关键看三项）</h3>
<pre><code>Requests/sec:   1850.32      # 每秒请求数，越高越好
Latency:         12.34ms     # 平均响应延迟，越低越好
Transfer/sec:     5.24MB     # 每秒流量
</code></pre>
<p><strong>出现高延迟或请求掉速</strong>：<br>
→ 服务瓶颈<br>
→ 网络瓶颈<br>
→ 代码问题<br>
→ 并发不足<br>
→ 看日志</p>
<hr>
<h3>6. 建议测试组合</h3>

线程（-t） | 并发连接（-c） | 持续时间（-d）
-- | -- | --
2 | 50 | 30s
4 | 100 | 60s
8 | 200 | 120s


<hr>
<p>不调戏接口，不怕真压。压得住的，是架构；压不住的，是幻想。<br>
脚本已给，怎么压自己选，问题在哪，日志里见。</p>
行，下面给你整一套**一键压测脚本**，专治手动麻烦，含 GET、POST 模式自动切换，自动生成临时 `post.lua` 文件，参数灵活配置。

保存为：`nm_bench.sh`
加执行权限：`chmod +x nm_bench.sh`
运行：`./nm_bench.sh`

---

### 🧨 脚本 `nm_bench.sh`

```bash
#!/bin/bash

# ========== 参数 ==========
URL=${1:-https://nm.h06i.com}
METHOD=${2:-GET}       # 支持 GET / POST
THREADS=${3:-4}
CONNECTIONS=${4:-100}
DURATION=${5:-60}
POST_DATA='{"username":"test","password":"123456"}'  # 默认 POST 数据
LUA_SCRIPT="/tmp/wrk_post.lua"

# ========== 检查 wrk ==========
if ! command -v wrk &> /dev/null; then
  echo "[ERROR] 未检测到 wrk，请先安装：brew install wrk"
  exit 1
fi

# ========== 生成 POST 脚本 ==========
if [[ "$METHOD" == "POST" ]]; then
  cat > "$LUA_SCRIPT" <<EOF
wrk.method = "POST"
wrk.body = '$POST_DATA'
wrk.headers["Content-Type"] = "application/json"
EOF
  echo "[INFO] 使用 POST 模式，目标：$URL"
  CMD="wrk -t${THREADS} -c${CONNECTIONS} -d${DURATION}s -s $LUA_SCRIPT $URL"
else
  echo "[INFO] 使用 GET 模式，目标：$URL"
  CMD="wrk -t${THREADS} -c${CONNECTIONS} -d${DURATION}s $URL"
fi

# ========== 执行压测 ==========
ulimit -n 100000
echo "[INFO] 开始压测..."
echo "[CMD] $CMD"
eval "$CMD"

# ========== 清理 ==========
if [[ -f "$LUA_SCRIPT" ]]; then
  rm "$LUA_SCRIPT"
fi
```

---

### 🛠️ 用法示例

```bash
# 默认 GET
./nm_bench.sh

# 指定 POST 请求
./nm_bench.sh https://nm.h06i.com/api/login POST 8 200 30
```

---

干净、利落、管用。
压得越狠，暴露得越全。


</html>