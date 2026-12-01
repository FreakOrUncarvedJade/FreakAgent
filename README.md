# AllFusion

[中文](README.md) | [English](README.en.md)

统一 Agent 平台：问数（Text-to-SQL / 写操作审批）、知识库 RAG 问答、租户与权限管理。

## 服务与端口

| 服务 | 目录 | 容器端口 | 宿主机端口 | 说明 |
| --- | --- | --- | --- | --- |
| frontend | `cherry-ui/` | 80 | 28080 | nginx 静态站点 + `/api` 反向代理 |
| unified_agent | `unified_agent/` | 8000 | 28000 | 统一入口：路由分诊、RAG / 问数车道编排 |
| doc_parser | `doc_parser/` | 8002 | 28002 | 文档解析 |
| kb_service | `kb_service/` | 8003 | 28003 | 知识库：灌库、分层切块、混合检索 |
| auth_service | `auth_service/` | 8004 | 28004 | 登录、租户、用户与权限、数据源 |
| query_gateway | `query_gateway/` | 8130 | 28130 | SQL 网关：只读查询 / 写操作预览与执行 |
| mysql | — | 3306 | 23306 | 平台库（元数据、租户、权限、数据源） |
| pg | — | 5432 | 25432 | pgvector 向量库 + LangGraph checkpoint |
| clickhouse | — | 8123 / 9000 | 28123 / 29000 | trace 库与业务分析表 |

端口统一用 28xxx 段，可与 SmartSchedulingAgent（8000-8004 / 8080）及本地 AllFusion（18xxx）同时运行。

## Docker 部署（推荐，全自包含）

整套栈自包含 MySQL 8.0、PostgreSQL 16 + pgvector、ClickHouse 24.8，首次启动自动执行
`docs/mysql/*.sql` 与 `docs/clickhouse/001_init.sql` 完成建库建表，无需外部数据库。

### 前置条件

- Docker Desktop（WSL2 后端）
- 模型目录（见下节）
- GPU 可选：compose 已声明 NVIDIA 设备预留；没有 NVIDIA GPU 时请删除
  `docker-compose.yml` 中的 `deploy.resources.reservations.devices` 段

### 模型资产

compose 通过 `AF_MODELS_DIR` 挂载两个只读模型目录：

| 子目录 | 用途 |
| --- | --- |
| `BAAI--bge-small-zh-v1.5` | 向量化（`AF_VECTOR_DIM=512`） |
| `bge-reranker-v2-m3` | 混合检索重排 |

```powershell
$env:AF_MODELS_DIR = "D:\models"   # 指向包含上面两个子目录的父目录
```

建议放在本机物理磁盘；放在 WSL2 跨盘挂载（9p）路径上会导致模型加载长时间阻塞。

### 启动与验证

```powershell
docker compose build
docker compose up -d
docker compose ps
```

访问 `http://127.0.0.1:28080/`。健康检查：

| 端点 | 期望 |
| --- | --- |
| `http://127.0.0.1:28080/` | 200，前端页面 |
| `http://127.0.0.1:28080/api/ua/health` | 200，`ready:true` |
| `http://127.0.0.1:28000/health`、`/ready` | 200，`checkpointer:postgres` |
| `http://127.0.0.1:28004/health` | 200，`mysql:true` |
| `http://127.0.0.1:28130/health` | 200，`ok:true`（ClickHouse 可达） |
| `http://127.0.0.1:28003/health` | 200 |
| `http://127.0.0.1:28002/health` | 200，`model_loaded:true` |

数据持久化在 `afp_mysql`、`afp_pgdata`、`afp_clickhouse` 等命名卷中：

```powershell
docker compose stop          # 停止
docker compose down          # 删除容器（保留数据卷）
docker compose down -v       # 连数据卷一起删除，下次启动重新初始化
```

## 本地开发（不用 Docker）

### 环境要求

- Windows（启动脚本为 PowerShell）
- Python 3.10+
- Node.js 18+
- PostgreSQL 16（pgvector 扩展；向量库与 LangGraph checkpoint）
- MySQL 5.7+（元数据、租户、权限）
- ClickHouse 24.x（可选，问数分析通道）
- Kafka + Kafka Connect（可选，CDC 镜像）
- nginx（可选，生产静态托管）

### 配置

复制模板并填写：

```powershell
Copy-Item .env.example .env
```

关键变量：

- `AF_SECRET_KEY`：Fernet 密钥（用于加密数据源密码），必填
- `AF_MYSQL_DSN`：平台库连接串
- `AF_VECTOR_DSN`：pgvector 连接串，`AF_VECTOR_DIM=512` 对应 `bge-small-zh-v1.5`
- `AF_CH_URL`：ClickHouse 地址
- `AF_KAFKA_CONNECT` / `AF_KAFKA_BROKERS`：CDC 镜像
- `AF_GATEWAY_SECRET`：内部服务 HMAC 签名密钥，`query_gateway/.env` 与
  `DataAnalyzeAgent/DataAnalyzeAgent/.env` 必须一致

生产环境建议：`AF_REGISTER_ENABLED=0`、`AF_COOKIE_SECURE=1`、
`AF_ALLOWED_ORIGINS` 填实际域名、`AF_ORIGIN_STRICT=1`。Docker 模式内置了开发用默认
密钥与数据库口令，生产部署必须通过环境变量覆盖。

### 启动

先确保 PostgreSQL（含 pgvector）、MySQL 已运行；用到问数/追踪时再起 ClickHouse、Kafka。
根目录 `.env` 配好后，每个服务单独开一个终端，按顺序启动：

```powershell
# 仓库根目录
python -m auth_service.app.main      # 认证与权限   8004
python -m kb_service.api.main        # 知识库       8003
python -m unified_agent.api.agent    # 统一入口     8000

# query_gateway 目录
python -m app.main                   # SQL 网关     8130

# doc_parser 目录
python -m app.main                   # 文档解析     8002
```

前端：

```powershell
cd cherry-ui
npm install
npm run dev                          # 开发服务器 5173，已代理到 8000 / 8003 / 8004
```

生产部署：

```powershell
cd cherry-ui
npm run build                        # 产物在 cherry-ui/dist
```

构建后由 nginx 加载 `deploy/nginx/allfusion.conf`：监听 8080，静态目录指向
`cherry-ui/dist`，`/api` 反向代理到上面的服务。

## 访问

Docker 模式：`http://127.0.0.1:28080/`；手动部署走 nginx：`http://127.0.0.1:8080/`；
前端开发模式：`http://127.0.0.1:5173/`。

## 远程访问（他人访问）

只转发前端端口（28080），**不要**把 MySQL / PostgreSQL / ClickHouse / query_gateway
端口暴露到公网。

### 同一局域网

放行防火墙后，他人访问 `http://<你的局域网IP>:28080`：

```powershell
netsh advfirewall firewall add rule name="AllFusion 28080" dir=in action=allow protocol=TCP localport=28080
```

### 任意地点：Tailscale

```powershell
powershell -ExecutionPolicy Bypass -File scripts\public_access.ps1 -Mode tailscale
```

输出 `https://<机器名>.<tailnet>.ts.net/`，仅同一 tailnet 内的设备可访问。需已登录
Tailscale，且 tailnet 启用了 HTTPS（MagicDNS）。停止：`tailscale serve reset`。

### 临时公网链接：Cloudflare Quick Tunnel

```powershell
powershell -ExecutionPolicy Bypass -File scripts\public_access.ps1 -Mode cloudflare
```

脚本会自动下载 `cloudflared`（走 `HTTPS_PROXY`）并打印形如
`https://xxx.trycloudflare.com` 的临时链接；按 `Ctrl+C` 结束，链接立即失效。
两种方式一起开：`-Mode both`。

隧道访问时 nginx 保留原始 `Host`，前后端同源，无需修改 `AF_ALLOWED_ORIGINS`。
公网演示前建议：`AF_REGISTER_ENABLED=0`（先建好账号）、更换 `AF_SECRET_KEY`
与数据库口令、HTTPS 下设置 `AF_COOKIE_SECURE=1`。

## 数据库初始化

Docker 模式自动执行，无需手工操作。手动部署按顺序执行：

1. `docs/mysql/*.sql`（平台库、账号、数据源、CDC、权限）
2. `docs/clickhouse/001_init.sql`（trace 库与业务分析表）
3. `query_gateway/sql/*.sql`（问数视图与 CDC DDL，可选）

## 权限模型

单租户多用户：`tenant` 下分 `owner` / `db_admin` / `member`。
租户所有者可管理成员与重置密码；数据源镜像与授权由 `db_admin` 维护。

## 许可证

[MIT](LICENSE)
