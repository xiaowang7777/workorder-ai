# 每租户独立 Compose 部署模板

本目录是 P1-02 的本地与集成环境参考实现。每个租户使用独立 Compose Project，因此应用、网络、数据卷、Secret 挂载、PostgreSQL/pgvector、Redis 和 MinIO 均由项目名物理分组；`tenant_id` 仍注入每个应用和数据服务，作为后续数据约束、日志和审计的纵深字段。

模板只初始化空 PostgreSQL 数据目录、Redis 数据目录、MinIO 数据目录和当前租户空桶，不包含 PDF、Chunk、向量、知识库记录或其他业务种子数据。

## 1. 前置条件

- Docker Engine 或 Docker Desktop；
- Docker Compose v2；
- 四个由 Secret Manager 或受控运维流程提供的租户专属 Secret 文件。

模板使用以下固定镜像基线：

| 组件 | 镜像 |
|---|---|
| PostgreSQL/pgvector | `pgvector/pgvector:0.8.2-pg17-bookworm` |
| Redis | `redis:7.4.9-alpine3.21` |
| MinIO | `quay.io/minio/minio:RELEASE.2025-09-06T17-38-46Z` |
| Java 构建/运行 | `eclipse-temurin:17.0.19_10-*-jammy` |

升级镜像前必须重新执行依赖、许可证、漏洞、备份恢复和双租户隔离验证，不能只移动为浮动 `latest` 标签。

## 2. 生成租户配置

生成器要求租户名称为 3～32 位小写 DNS 安全字符串，租户 ID 为 UUID，API 宿主端口位于 1024～65535。以下命令只写非敏感配置和 Secret 文件路径：

```bash
deploy/compose/bin/generate-tenant-env.sh \
  --tenant-slug tenant-a \
  --tenant-id 018f47a0-3f4a-7b21-9d4c-111111111111 \
  --api-port 18081 \
  --secret-dir /secure/workorder-ai/tenant-a \
  --output /tmp/workorder-tenant-a.env
```

为第二个租户使用不同的 slug、UUID、API 端口、Secret 目录和输出文件。相同参数重复执行会原子替换为相同内容，可安全用于配置恢复；生成中断不会留下半份配置。

生成文件包含：

- 独立 `COMPOSE_PROJECT_NAME`；
- 固定 `TENANT_ID` 和 `TENANT_SLUG`；
- 租户专属对象桶与队列命名空间；
- PostgreSQL、Redis、对象存储访问凭证的外部文件引用；
- 固定版本镜像引用。

## 3. 准备 Secret

启动前必须在 `--secret-dir` 指定的位置提供以下文件，目录和文件建议分别限制为 `0700` 与 `0600`：

| 文件 | 用途 |
|---|---|
| `postgres-password` | 当前租户 PostgreSQL 账号密码 |
| `redis-password` | 当前租户 Redis 密码 |
| `object-storage-access-key` | 当前租户 MinIO 根访问标识 |
| `object-storage-secret-key` | 当前租户 MinIO 根密钥 |

仓库不创建、保存或展示这些值。生产环境应由 Secret Manager 在部署时注入；不要把 Secret 放入 `.env`、Compose 文件、镜像层、命令参数或 Git。

## 4. 校验与启动

Compose 静态解析不需要连接 Docker daemon，也不会启动容器：

```bash
docker compose \
  --env-file /tmp/workorder-tenant-a.env \
  -f deploy/compose/compose.yaml \
  config --quiet
```

Secret 文件准备完成后启动租户：

```bash
docker compose \
  --env-file /tmp/workorder-tenant-a.env \
  -f deploy/compose/compose.yaml \
  up --build --detach
```

只有 API 的 `8080` 会映射到配置的宿主回环端口。PostgreSQL、Redis、MinIO、MinIO Console 和 Worker 均不发布宿主端口。数据面位于禁止直接出网的内部网络；API 另接入口网络，Worker 另接受控出网网络。

`object-storage-init` 在 MinIO 健康后幂等创建当前租户空桶，完成后退出。API 与 Worker 等待该步骤成功以及 PostgreSQL、Redis 健康后再启动。

## 5. 双租户隔离验收

分别生成 tenant-a 与 tenant-b 后，可检查渲染结果：

```bash
docker compose --env-file /tmp/workorder-tenant-a.env \
  -f deploy/compose/compose.yaml config --format json

docker compose --env-file /tmp/workorder-tenant-b.env \
  -f deploy/compose/compose.yaml config --format json
```

两份结果必须具有不同的 Project 名、API 端口、网络名、数据卷名、Secret 对象名/文件路径、对象桶、队列命名空间和 `tenant_id`。`architecture-tests` 会自动覆盖成功生成、非法输入拒绝、边界值、重复生成恢复以及制品无明文 Secret/业务数据。

## 6. 停止与恢复边界

```bash
docker compose \
  --env-file /tmp/workorder-tenant-a.env \
  -f deploy/compose/compose.yaml \
  down
```

普通 `down` 保留租户数据卷，重新 `up` 可恢复。`down --volumes` 会不可逆删除该租户本地 PostgreSQL、Redis 和对象存储数据，只能在明确销毁测试租户时执行。

当前应用骨架尚未连接数据库、队列或对象存储；P1-02 只交付独立数据面和配置契约。Flyway Schema、固定租户上下文、OIDC 和业务表由后续 Phase 1 issue 实现。
