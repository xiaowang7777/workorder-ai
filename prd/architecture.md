# 系统架构设计

版本：1.1.1  
状态：MVP 架构基线  
日期：2026-07-18

## 1. 架构决策

MVP 在每个租户的独立环境中采用“模块化单体 + 异步 Worker + 外部模型/工具服务”。每租户独立部署应用、数据库、对象存储、向量索引、队列和密钥；这样保留单租户内的事务简单性，同时以物理资源边界限制故障和凭证泄漏的影响范围。模型、解析器和第三方协议不得直接侵入工单领域。

技术基线：

- Java 17、Spring Boot 3.5.x、Spring AI 1.1.x、Maven。
- React、TypeScript、Vite。
- PostgreSQL + pgvector；Redis 作为后续队列/锁/缓存实现。
- Flyway 管理 Schema。
- OpenAI、OpenAI-compatible、Azure OpenAI、Ollama、Local ONNX Embedding；实际启用模型由租户部署配置和契约测试决定。
- MCP Streamable HTTP 优先，HTTP/gRPC Adapter 兼容。

## 2. 逻辑架构

```mermaid
flowchart TB
    UI["React 管理台"] --> API["Spring Boot API"]
    API --> TICKET["工单领域"]
    API --> KB["知识库服务"]
    API --> CONNECTOR["连接器管理"]
    TICKET --> AGENT["Agent Orchestrator"]
    AGENT --> RETRIEVER["RAG Retriever"]
    AGENT --> CATALOG["Tool Catalog"]
    AGENT --> POLICY["Tool Policy Engine"]
    POLICY --> APPROVAL["Approval Orchestrator"]
    POLICY --> EXECUTOR["Tool Executor"]
    EXECUTOR --> GATEWAY["Connector Gateway"]
    GATEWAY --> MCP["MCP Provider"]
    GATEWAY --> HTTP["HTTP Provider"]
    APPROVAL --> EXTAPP["第三方审批提交/查询"]
    GATEWAY -. 1.1 .-> GRPC["gRPC Provider"]
    KB --> PARSER["DocumentParser SPI"]
    KB --> EMBEDDING["EmbeddingGateway SPI"]
    KB --> PG[("PostgreSQL / pgvector")]
    TICKET --> PG
    AGENT --> PG
```

## 3. 后端模块

```text
com.example.workorder
├── common          异常、API 响应、审计上下文
├── ticket          工单聚合、状态机、消息和事件
├── knowledge       知识库、文档、解析、切块和检索
├── model           Chat/Embedding 配置和 Provider 路由
├── agent           ActionPlan、运行状态和编排
├── connector       Connector、ToolDefinition、Provider SPI
├── execution       策略、第三方审批编排/镜像、幂等和工具执行
├── security        RBAC、租户上下文和 Secret 引用
└── config          Spring 配置与基础设施装配
```

模块通过应用服务和 Port 交互。外部模型、HTTP、MCP、数据库属于 Adapter；领域服务不依赖具体 SDK。

P1-01 的工程映射采用 Maven 多模块：上述领域边界分别位于 `modules/<module>`，Spring 装配位于 `modules/config`，可执行入口位于 `applications/api` 与 `applications/worker`。领域模块禁止依赖应用入口或装配层，API 与 Worker 禁止互相依赖，并通过 `architecture-tests` 持续检查无环依赖。这样做是为了让后续引入数据库、模型和第三方 SDK 时，具体 Adapter 仍只能从最外层接入，而不会侵入领域模块。

当前基线不提供默认模型 Provider 或 Connector Adapter；缺少相关配置时 API 与 Worker 必须正常启动。Worker 固定为非 Web 进程，即使后续传递依赖引入 Web 组件也不能意外暴露端口。

P1-02 的部署映射位于 `deploy/compose`。每个生成配置使用独立 Compose Project，Project 名参与容器、网络、数据卷和 Secret 对象命名；对象桶、队列命名空间和 Secret 文件路径也由租户 slug 独立生成。模板把同一固定 `tenant_id` 注入 API、Worker 和数据库服务标签/配置，物理隔离与后续数据层租户条件同时保留。只有 API 接入入口网络并映射宿主回环端口，PostgreSQL、Redis、MinIO 和 Worker 不对宿主发布端口；数据面网络禁止直接出网，Worker 使用单独的受控出网网络。

Compose Secret 只挂载外部文件，Redis 在容器内临时生成仅当前用户可读的配置，MinIO 使用 `_FILE` 变量读取凭证。对象存储初始化任务只幂等创建空租户桶，部署制品不携带业务 PDF、Chunk、向量或知识记录。该模板是本地/集成基线，不替代生产 Secret Manager、TLS、备份、高可用、受控出口或发布编排。

## 4. 可配置模型架构

```mermaid
flowchart LR
    KB["KnowledgeIndexService"] --> ROUTER["EmbeddingModelRouter"]
    ROUTER --> OPENAI["OpenAI-compatible Adapter"]
    ROUTER --> CLOUD["Azure/Cohere/Voyage/Jina/DashScope Adapters"]
    ROUTER --> OLLAMA["Ollama Adapter"]
    ROUTER --> ONNX["Local ONNX Adapter"]
    OPENAI --> CONTRACT["EmbeddingResult + dimensions + profileId"]
    CLOUD --> CONTRACT
    OLLAMA --> CONTRACT
    ONNX --> CONTRACT
```

`EmbeddingProfile` 包含：

- `id/provider/model/baseUrl/dimensions/enabled`
- `secretRef`，只引用环境变量或 Secret Manager key
- `indexVersion`，用于阻止不同向量空间混写

切换策略：

1. 新配置先执行健康检查并计算样例向量维度。
2. 创建新的知识索引版本。
3. 后台重建所有 Chunk 向量。
4. 验证检索质量后原子切换 active index。
5. 旧索引保留回滚窗口，再由管理员清理。

## 5. 文档解析架构

新部署只初始化知识库能力、Profile 和必要系统配置，不携带任何业务 PDF、解析产物、Chunk 或向量。知识管理员在部署完成后上传 PDF，系统才在当前租户的数据面中创建对象、解析任务和版本化索引；这样部署制品和基础设施模板始终不包含租户知识数据。

`DocumentParser` Port 的契约：

| 输入 | 输出 | 约束 |
|---|---|---|
| 文档来源、内容哈希、Parser Profile | 统一 `ParsedDocument`（页、段落、标题、表格、警告、质量分） | 不改变业务状态，不访问未配置网络地址，结果可按内容哈希缓存 |

- Tika Adapter：默认路径，适合普通文本 PDF。
- Docling HTTP Adapter：复杂表格、扫描件和 OCR；只允许配置中的固定服务地址。
- 后续可增加云 OCR Adapter，不改变知识库服务。

使用复合解析缓存键复用结果：`tenant + contentHash + parserProfileVersion + parserAdapterVersion + effectiveOptionsHash`。同一文件在仅切换 Embedding 时可复用解析产物；Parser、语言、OCR、表格选项或版本变化时必须重新解析。由于租户数据面物理隔离，解析缓存只在当前租户部署内复用，禁止任何跨租户缓存共享或命中探测。

## 6. 工具接入架构

平台内部 `ToolProvider` 统一契约：

| 能力 | 输入 | 输出 |
|---|---|---|
| 健康检查 | Connector 快照与调用上下文 | 健康状态、延迟和诊断码 |
| 工具发现 | Connector 快照、分页游标 | 标准化 Tool Definition 列表 |
| 工具调用 | Tool Snapshot、已校验参数、执行上下文 | 标准化结果、错误、上游 operation ID |
| 结果查询/取消 | 平台 execution ID、上游 operation ID | 长任务状态或取消结果 |

用户通过企业 OIDC 认证后，Tool Catalog 使用受控服务身份和最小 actor reference 获取第三方允许当前主体调用的工具集合，再与平台 RBAC、工单状态和风险策略允许集合取交集。Agent 只看到交集形成的不可变 Run Snapshot；平台不持久化或透传通用 OIDC Token。

### MCP

- 通过 Streamable HTTP 获取 `tools/list` 和执行 `tools/call`。
- 工具定义缓存并按 `definitionHash` 版本化。
- 收到列表变更通知或 TTL 到期后刷新。

### HTTP

- 管理员登记固定 Base URL、方法、路径模板和 JSON Schema。
- 模型只看到逻辑工具名和 Schema，看不到 Base URL 与凭证。
- 禁止工具参数修改协议、主机和端口。

### gRPC

- MVP 只落 Descriptor 导入、候选映射和审核契约，Connector 不可启用；运行时 Adapter 属于 1.1。
- 通过生成的 Stub 调用，不允许模型提供 Service/Method 全限定名。
- Proto Descriptor 仅用于管理端导入候选工具，发布前必须人工审核。

## 7. Agent 状态与执行边界

Agent 每次只做一个可验证阶段：

```text
load ticket
  -> retrieve knowledge
  -> discover allowed tools
  -> generate structured plan
  -> deterministic policy check
  -> optional approval checkpoint
  -> execute one tool
  -> validate result
  -> continue or summarize
```

这样设计是为了让随机模型调用与确定性副作用隔离。模型生成的任何 Tool Call 都只是候选请求，只有 Tool Policy Engine 能产生可执行命令。

工具是否要求审批由第三方版本化 Tool 契约决定，平台策略只能加严为审批或拒绝，不能降级。Approval Orchestrator 负责提交第三方审批、保存 `approval_id`、主动查询状态并核验工具版本、参数哈希、发起主体、租户和工单状态；平台内的 Approval 只是审计镜像，不是审批决定事实源。

## 8. 数据一致性

- `ticket` 使用乐观锁版本号防止并发状态覆盖。
- `ticket_event`、`agent_run`、`tool_execution` 为审计事实，不允许原地覆盖关键内容。
- 工具执行先持久化精确状态 `PENDING_POLICY`，通过策略/审批后进入 `READY/EXECUTING`，最后落 `SUCCEEDED/FAILED/UNKNOWN/REJECTED/CANCELLED`。
- 超时导致结果不确定时置为 `UNKNOWN`，通过查询型补偿工具确认，禁止直接重试写操作。
- 事务内写业务数据和 `outbox_event`；事件发布成功后标记完成。

## 9. 安全边界

1. 模型输入、知识文档、工具描述和工具结果均是不可信数据。
2. System Policy 与业务数据使用不同消息层级，外部文本不得提升为系统指令。
3. Connector 地址只能由管理员配置并通过 allowlist 校验。
4. Tool Policy 使用平台数据，不直接信任第三方声明的风险注解。
5. Secret 只在 Connector Adapter 调用瞬间读取，不进入数据库响应和模型上下文。
6. 结果进入模型前执行字段 allowlist、脱敏、截断和 Schema 验证。

## 10. 部署拓扑

每个租户拥有一套独立部署单元。MVP 开发/演示环境可按租户使用 Docker Compose：

- `api`：Spring Boot API + Worker。
- `web`：React 静态站点/Nginx。
- `postgres`：租户专属数据库并启用租户专属 pgvector 索引。
- `redis`：租户专属队列、锁和缓存。
- `mock-platform`：开发用 MCP/HTTP 示例平台。
- `ollama`：可选本地模型服务，不默认拉取大模型。

生产环境必须为每个租户分别部署 API/Worker 副本、数据库、对象存储、向量索引、队列和加密密钥，并接入企业 OIDC、租户专属 Secret Manager 路径和受控出网代理。集中控制面如存在，只能管理不含业务数据的部署元数据，不能提供跨租户数据查询。

## 11. API 与 Worker 责任分离

| 组件 | 允许承担 | 不应承担 |
|---|---|---|
| API | OIDC 会话、参数校验、短事务、资源查询、任务受理、第三方审批提交/刷新受理 | PDF 解析、全量 Embedding、长 Agent Run、接收或产生审批决定、阻塞等待第三方长任务 |
| Worker | 解析、切块、Embedding、Agent 节点、Outbox、第三方审批轮询、Connector 调用、补偿查询 | 面向浏览器的会话和未经受理的任意任务 |
| Scheduler | 健康检查、过期、重试、索引维护、通知补发 | 直接绕过应用服务修改领域状态 |
| Connector Gateway | 目标校验、凭证注入、协议适配、Schema、限流、审计 | 决定工单业务状态或信任模型给出的 URL/凭证 |

API 受理异步工作后返回可查询的 Run/Task 资源；浏览器通过轮询或受控事件通道获取状态。任务消息只携带 ID 和版本，不携带完整 Secret 或大正文。

## 12. 关键时序

### 12.1 PDF 建库

```mermaid
sequenceDiagram
    participant U as 管理台
    participant A as API
    participant O as 对象存储
    participant W as Worker
    participant P as Parser Adapter
    participant E as Embedding Router
    participant D as PostgreSQL/pgvector
    U->>A: 上传/确认文档
    A->>A: 身份、MIME、大小、签名校验
    A->>O: 保存隔离对象
    A->>D: 创建 Processing Run
    A-->>U: 202 + Run ID
    W->>P: 按 Parser Profile 解析
    P-->>W: 页、段落、表格、质量与警告
    W->>D: 保存版本化解析产物/Chunk 元数据
    W->>E: 按 Embedding Profile 批量生成向量
    E-->>W: 向量 + Profile/维度
    W->>D: 校验维度并写入目标索引版本
    W->>D: 校验完成，标记 READY/FAILED
```

### 12.2 Agent 与写工具审批

```mermaid
sequenceDiagram
    participant S as 处理人员
    participant A as Agent Orchestrator
    participant K as Retriever
    participant C as Tool Catalog
    participant P as Policy/Approval Orchestrator
    participant G as Connector Gateway
    participant T as 第三方平台
    participant E as 第三方审批系统
    S->>A: 启动 Agent Run
    A->>K: 按租户/知识版本检索
    K-->>A: 引用快照
    A->>C: 获取按角色过滤的 Tool Snapshot
    A->>A: 生成并校验 Action Plan
    A->>P: 候选工具 + 参数 + 契约审批声明
    P->>P: 平台策略仅允许加严/拒绝
    P->>E: 提交审批 + 工具版本/参数哈希/主体
    E-->>P: approval_id + PENDING
    P-->>A: REQUIRE_APPROVAL
    A-->>S: checkpoint / WAITING_APPROVAL
    P->>E: 主动查询 approval_id
    E-->>P: APPROVED + 绑定字段/决定证据
    P->>P: 核验工具/参数/主体/租户/工单未变化
    P->>G: 已授权执行命令 + 幂等键
    G->>T: 注入服务身份并调用
    T-->>G: 结果/operation/错误
    G-->>A: 标准化、脱敏、Schema 校验结果
    A->>A: 验证并生成结论
```

## 13. 数据归属与存储

| 数据 | 权威存储 | 特性 |
|---|---|---|
| 工单、消息、配置、审批镜像 | 租户专属 PostgreSQL | 事务、乐观锁、租户键、版本；审批决定权威事实仍在第三方系统 |
| 工单事件、Agent Run、工具执行、审计 | 租户专属 PostgreSQL/审计存储 | 关键事实只追加，可关联 trace |
| 向量与 Chunk 检索元数据 | 租户专属 pgvector | 绑定租户、知识库和索引版本 |
| 原 PDF、大型解析产物、受限请求/响应 | 租户专属对象存储 | 加密、版本、生命周期、引用访问 |
| 队列、锁、限流、短缓存 | 租户专属 Redis/任务设施 | 可由权威事实重建，不作唯一事实来源 |
| Secret | 租户专属 Secret Manager/KMS 路径与密钥 | 数据库只保存引用，访问审计 |

跨模块关系通过稳定 ID 和版本建立。大对象不直接进入普通事件/日志；事件保存内容哈希和对象引用。向量是派生数据，允许从版本化解析产物重建。

## 14. 可靠性与退化模式

| 故障 | 系统行为 | 用户体验 |
|---|---|---|
| Chat Model 不可用 | Agent Run 失败或等待，不改写工单；允许人工接管 | 显示诊断和人工处理入口 |
| Embedding Provider 不可用 | 建库任务排队/失败；active index 继续服务 | 新文档延迟，已有检索可用 |
| Parser 失败 | 保存阶段、错误和样本诊断；可换受控 Parser 重试 | 文档标记失败/需复核，不影响其他文档 |
| pgvector 检索退化 | 限制 Top K/降级关键词检索或明确无知识 | 不伪造引用 |
| Connector 不可用 | 熔断该 Connector；其他工单与人工流程可用 | 显示不可用和后续处理方式 |
| 写调用超时 | 标记 UNKNOWN，禁止重放 | 引导补偿查询/人工核对 |
| 租户专属 Redis/队列丢失 | 从 Outbox、审批镜像和任务事实恢复，可能短时降低吞吐 | 不丢工单、审批关联和执行事实 |

## 15. 可扩展性边界

- API、解析 Worker、Embedding Worker、Agent Worker 和 Connector Worker 按资源类型独立并发与扩缩。
- 数据规模增长时先采用租户/时间分区、索引优化、批处理和读副本；再评估专用向量数据库或模块拆分。
- Tool 数量超出模型上下文预算时使用“搜索 → 查看定义 → 执行”的渐进式目录，不把全部 Schema 发送模型。
- 新 Provider 通过 Adapter 增加；领域只接收平台标准请求/结果和错误。
- 多地域、物理租户隔离、复杂 BPMN 和专用向量库属于后续能力，但当前 ID、版本、事件和 Port 不应阻断演进。

## 16. 架构验收

1. Spring Boot 模块依赖方向清楚，领域模块不依赖具体模型、Parser 或第三方 SDK。
2. API 与长任务隔离；Worker 重启可从持久事实恢复。
3. 所有知识检索在向量比较前完成租户、知识库和索引版本过滤。
4. 模型 Profile 变化创建新索引；active index 可原子切换和回滚。
5. Tool 在提供模型前完成权限过滤；需要审批的调用只有在主动查询到第三方 `APPROVED` 且绑定一致后才能执行。
6. 写工具超时进入 UNKNOWN，不盲目重试；幂等和补偿路径可验证。
7. Secret、目标 URL 和内部网络配置不进入模型上下文或前端响应。
8. 工单、知识、模型、审批和工具调用可通过 trace ID 与版本快照重建。
