# 开发指南

## 1. 工程基线

- Java 17
- Spring Boot 3.5.16
- Maven 3.9.16（通过 Maven Wrapper 固定）
- JUnit 5、AssertJ、ArchUnit、JaCoCo

仓库采用 Maven 多模块结构。API 与 Worker 共享领域模块，但拥有独立启动入口和可执行制品，从工程层面避免长任务与浏览器请求生命周期耦合。

## 2. 模块结构

| 路径 | Maven 制品 | 责任边界 |
|---|---|---|
| `modules/common` | `workorder-common` | 跨模块最小契约、错误语义和上下文类型 |
| `modules/ticket` | `workorder-ticket` | 工单聚合、状态机、消息和事件 |
| `modules/knowledge` | `workorder-knowledge` | 知识库、文档、解析、切块和检索 |
| `modules/model` | `workorder-model` | Chat/Embedding 配置、路由和 Provider Port |
| `modules/agent` | `workorder-agent` | Action Plan、运行状态和编排 |
| `modules/connector` | `workorder-connector` | Connector、工具定义和协议 Port |
| `modules/execution` | `workorder-execution` | 策略、第三方审批镜像、幂等和工具执行 |
| `modules/security` | `workorder-security` | RBAC、租户上下文和 Secret 引用 |
| `modules/config` | `workorder-config` | Spring 装配和基础设施 Adapter 配置 |
| `applications/api` | `workorder-api` | 浏览器/API 请求入口和短事务受理 |
| `applications/worker` | `workorder-worker` | 后台任务入口，不暴露 Web 服务 |
| `architecture-tests` | `workorder-architecture-tests` | 模块声明、无环依赖和 API/Worker 隔离回归 |

依赖规则：

1. `common` 不依赖业务模块。
2. 领域模块不得依赖 `api`、`worker` 或 `config`。
3. `config` 位于装配层，具体 SDK 和 Adapter 只能从该层接入。
4. `api` 与 `worker` 互不依赖，跨进程工作只通过后续定义的任务契约交互。
5. 架构测试会阻断包级循环依赖；新增模块必须声明稳定模块名。

## 3. 构建与测试

首次执行会下载固定版本 Maven 和项目依赖：

```bash
./mvnw verify
```

`verify` 同时执行：

- Java 17、Maven 3.9.x 和依赖收敛检查；
- API/Worker 无外部模型和 Connector 配置的启动测试；
- ArchUnit 模块边界与无环依赖测试；
- JaCoCo 指令覆盖率 80% 门禁；
- API/Worker 可执行 JAR 打包。

## 4. 运行

先执行一次 `./mvnw package`，再启动对应制品：

```bash
java -jar applications/api/target/workorder-api-0.1.0-SNAPSHOT-exec.jar
java -jar applications/worker/target/workorder-worker-0.1.0-SNAPSHOT-exec.jar
```

API 默认使用 `8080` 端口。Worker 强制使用非 Web 模式并保持进程存活；在队列能力落地前它不会主动执行任务。

当前不要求配置模型或 Connector。后续接入外部实现时必须采用条件装配，并继续保证两类配置都缺失时 API 与 Worker 可以启动。

## 5. 每租户部署模板

`deploy/compose` 提供 P1-02 的本地与集成环境参考实现。租户配置生成器会固定 `tenant_id`，并派生独立 Compose Project、对象桶、队列命名空间和四个 Secret 文件引用。Compose Project 自动为网络、卷和 Secret 对象加租户项目前缀，因此 tenant-a 与 tenant-b 不会共享数据面资源。

模板包含 API、Worker、PostgreSQL/pgvector、Redis 和 MinIO。只有 API 映射到宿主回环地址；数据库、队列、对象存储和 Worker 只存在于租户内部网络。MinIO 初始化任务仅创建空桶，不写入 PDF、Chunk、向量或知识记录。

部署模板验收属于 `architecture-tests`，覆盖：

- 生成两个租户时资源标识与 Secret 引用全部不同；
- 非法 slug、UUID、端口或 Secret 路径在写入配置前拒绝；
- slug/端口边界和重复生成恢复；
- 固定版本镜像、非 root 应用容器和 `tenant_id` 纵深配置；
- Compose/Docker 制品不包含明文 Secret、业务 PDF 或业务 SQL。

具体命令和 Secret 准备要求见 [`deploy/compose/README.md`](../deploy/compose/README.md)。

## 6. 当前交付边界

当前基线不创建业务 API、数据库表、OIDC、工单状态机、模型 Provider 或 Connector Adapter；Redis 仅作为每租户独立队列/缓存资源启动，尚未接入应用任务协议。这些能力分别由后续 Phase 1/2/4 issue 实现。本阶段建立可以承载这些能力且可自动验证的工程与部署边界。
