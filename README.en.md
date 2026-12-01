# AllFusion

[English](README.en.md) | [中文](README.md)

A unified Agent platform: data Q&A (Text-to-SQL / write-operation approval), knowledge-base RAG Q&A, and tenant and permission management.

## Services and ports

| Service | Directory | Container port | Host port | Description |
| --- | --- | --- | --- | --- |
| frontend | `cherry-ui/` | 80 | 28080 | nginx static site + `/api` reverse proxy |
| unified_agent | `unified_agent/` | 8000 | 28000 | Unified entry point: routing triage, RAG / data-Q&A lane orchestration |
| doc_parser | `doc_parser/` | 8002 | 28002 | Document parsing |
| kb_service | `kb_service/` | 8003 | 28003 | Knowledge base: ingestion, hierarchical chunking, hybrid retrieval |
| auth_service | `auth_service/` | 8004 | 28004 | Login, tenants, users and permissions, data sources |
| query_gateway | `query_gateway/` | 8130 | 28130 | SQL gateway: read-only queries / write-operation preview and execution |
| mysql | — | 3306 | 23306 | Platform database (metadata, tenants, permissions, data sources) |
| pg | — | 5432 | 25432 | pgvector vector store + LangGraph checkpoint |
| clickhouse | — | 8123 / 9000 | 28123 / 29000 | Trace database and business analytics tables |

All host ports use the 28xxx range, so the stack can run alongside SmartSchedulingAgent (8000-8004 / 8080) and a local AllFusion instance (18xxx).

## Docker deployment (recommended, fully self-contained)

The stack is self-contained with MySQL 8.0, PostgreSQL 16 + pgvector, and ClickHouse 24.8. On first startup it automatically executes
`docs/mysql/*.sql` and `docs/clickhouse/001_init.sql` to create databases and tables — no external database required.

### Prerequisites

- Docker Desktop (WSL2 backend)
- Model directory (see next section)
- GPU optional: the compose file declares an NVIDIA device reservation; if you do not have an NVIDIA GPU, remove the
  `deploy.resources.reservations.devices` section in `docker-compose.yml`

### Model assets

Compose mounts two read-only model directories via `AF_MODELS_DIR`:

| Subdirectory | Purpose |
| --- | --- |
| `BAAI--bge-small-zh-v1.5` | Embedding (`AF_VECTOR_DIM=512`) |
| `bge-reranker-v2-m3` | Hybrid retrieval reranking |

```powershell
$env:AF_MODELS_DIR = "D:\models"   # points to the parent directory containing the two subdirectories above
```

Keep the models on a local physical disk; placing them on a WSL2 cross-drive mount (9p) path will cause model loading to block for a long time.

### Start and verify

```powershell
docker compose build
docker compose up -d
docker compose ps
```

Open `http://127.0.0.1:28080/`. Health checks:

| Endpoint | Expected |
| --- | --- |
| `http://127.0.0.1:28080/` | 200, frontend page |
| `http://127.0.0.1:28080/api/ua/health` | 200, `ready:true` |
| `http://127.0.0.1:28000/health`, `/ready` | 200, `checkpointer:postgres` |
| `http://127.0.0.1:28004/health` | 200, `mysql:true` |
| `http://127.0.0.1:28130/health` | 200, `ok:true` (ClickHouse reachable) |
| `http://127.0.0.1:28003/health` | 200 |
| `http://127.0.0.1:28002/health` | 200, `model_loaded:true` |

Data is persisted in named volumes such as `afp_mysql`, `afp_pgdata`, and `afp_clickhouse`:

```powershell
docker compose stop          # stop
docker compose down          # remove containers (keep data volumes)
docker compose down -v       # remove data volumes too; reinitialize on next startup
```

## Local development (without Docker)

### Requirements

- Windows (startup scripts are PowerShell)
- Python 3.10+
- Node.js 18+
- PostgreSQL 16 (pgvector extension; vector store and LangGraph checkpoint)
- MySQL 5.7+ (metadata, tenants, permissions)
- ClickHouse 24.x (optional, data-Q&A analytics channel)
- Kafka + Kafka Connect (optional, CDC mirroring)
- nginx (optional, production static hosting)

### Configuration

Copy the template and fill it in:

```powershell
Copy-Item .env.example .env
```

Key variables:

- `AF_SECRET_KEY`: Fernet key (used to encrypt data-source passwords), required
- `AF_MYSQL_DSN`: platform database connection string
- `AF_VECTOR_DSN`: pgvector connection string; `AF_VECTOR_DIM=512` corresponds to `bge-small-zh-v1.5`
- `AF_CH_URL`: ClickHouse address
- `AF_KAFKA_CONNECT` / `AF_KAFKA_BROKERS`: CDC mirroring
- `AF_GATEWAY_SECRET`: HMAC signing key for internal services; must be identical in `query_gateway/.env` and
  `DataAnalyzeAgent/DataAnalyzeAgent/.env`

Production recommendations: `AF_REGISTER_ENABLED=0`, `AF_COOKIE_SECURE=1`,
set `AF_ALLOWED_ORIGINS` to your actual domain, and `AF_ORIGIN_STRICT=1`. Docker mode ships with development
default keys and database passwords — production deployments must override them via environment variables.

### Start

First make sure PostgreSQL (with pgvector) and MySQL are running; start ClickHouse and Kafka only when using data Q&A / tracing.
After configuring the root `.env`, open a separate terminal for each service and start them in order:

```powershell
# repository root
python -m auth_service.app.main      # auth and permissions   8004
python -m kb_service.api.main        # knowledge base         8003
python -m unified_agent.api.agent    # unified entry point    8000

# query_gateway directory
python -m app.main                   # SQL gateway            8130

# doc_parser directory
python -m app.main                   # document parsing       8002
```

Frontend:

```powershell
cd cherry-ui
npm install
npm run dev                          # dev server 5173, already proxied to 8000 / 8003 / 8004
```

Production build:

```powershell
cd cherry-ui
npm run build                        # output in cherry-ui/dist
```

After building, have nginx load `deploy/nginx/allfusion.conf`: it listens on 8080, serves the static files from
`cherry-ui/dist`, and reverse-proxies `/api` to the services above.

## Access

Docker mode: `http://127.0.0.1:28080/`; manual deployment via nginx: `http://127.0.0.1:8080/`;
frontend dev mode: `http://127.0.0.1:5173/`.

## Remote access (sharing with others)

Only forward the frontend port (28080). **Never** expose MySQL / PostgreSQL / ClickHouse / query_gateway
ports to the public internet.

### Same LAN

Allow the firewall rule, then others can open `http://<your-LAN-IP>:28080`:

```powershell
netsh advfirewall firewall add rule name="AllFusion 28080" dir=in action=allow protocol=TCP localport=28080
```

### From anywhere: Tailscale

```powershell
powershell -ExecutionPolicy Bypass -File scripts\public_access.ps1 -Mode tailscale
```

It prints `https://<machine>.<tailnet>.ts.net/`, reachable only by devices in the same tailnet.
Requires a signed-in Tailscale client and HTTPS (MagicDNS) enabled on the tailnet. Stop with:
`tailscale serve reset`.

### Temporary public link: Cloudflare Quick Tunnel

```powershell
powershell -ExecutionPolicy Bypass -File scripts\public_access.ps1 -Mode cloudflare
```

The script downloads `cloudflared` automatically (using `HTTPS_PROXY`) and prints a temporary
`https://xxx.trycloudflare.com` link; press `Ctrl+C` to stop and the link expires immediately.
Use `-Mode both` to start both at once.

Behind a tunnel nginx keeps the original `Host`, so the frontend and API stay same-origin and
`AF_ALLOWED_ORIGINS` needs no change. Before a public demo, set `AF_REGISTER_ENABLED=0`
(create accounts first), rotate `AF_SECRET_KEY` and database passwords, and set
`AF_COOKIE_SECURE=1` when using HTTPS.

## Database initialization

Docker mode runs this automatically — no manual steps needed. For manual deployment, run in order:

1. `docs/mysql/*.sql` (platform database, accounts, data sources, CDC, permissions)
2. `docs/clickhouse/001_init.sql` (trace database and business analytics tables)
3. `query_gateway/sql/*.sql` (data-Q&A views and CDC DDL, optional)

## Permission model

Single tenant, multiple users: a `tenant` contains `owner` / `db_admin` / `member` roles.
The tenant owner can manage members and reset passwords; data-source mirroring and authorization are maintained by `db_admin`.

## License

[MIT](LICENSE)