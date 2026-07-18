# API 与数据契约规格

版本：1.1.1  
状态：MVP 基线  
日期：2026-07-18  
适用范围：智能工单、RAG、Agent 编排、Connector 与工具执行管理面 API，以及支撑这些能力的逻辑数据模型。

## 1. 设计目标与边界

本规格定义客户端、平台模块和持久化层之间必须稳定遵守的产品/技术契约。它不限定 Java 类、数据库品牌或表结构实现，也不包含第三方平台自身的业务 API。

P1-01 仅交付 API/Worker 工程启动入口和模块边界；P1-02 增加每租户独立数据面与部署配置，但仍不新增业务路由、请求/响应结构或数据表。`/api/v1` 下的业务契约从对应后续 issue 实现时开始生效；Worker 不提供面向浏览器的 API。该边界避免把工程或数据面可启动误解为尚未实现的业务接口已经可用。

核心原则：

- API 以当前物理租户部署内的资源为中心；每个租户拥有独立应用与数据面，`tenantId` 继续作为纵深防御和审计字段。
- 模型输出、文档内容、Connector 元数据和工具结果均视为不可信输入；API 的授权、状态机和参数校验不能委托给模型。
- Agent Run 启动后绑定 Prompt、知识库、工具目录和策略的不可变版本或快照。这样做是为了保证审批、重放和审计看到的是同一组事实。
- 工单事件、Agent 运行、工具执行、第三方审批查询镜像和审计事件是事实记录；审批决定的权威事实位于第三方审批系统，平台镜像只追加且不允许本地伪造决定。
- 写工具遇到超时或网络中断时，结果可进入 `UNKNOWN`，不得把“不知道是否成功”简化为失败并自动重试。

## 2. 统一 API 约定

### 2.1 协议与命名

| 项目 | 契约 |
|---|---|
| Base Path | `/api/v1` |
| 传输 | 生产环境仅 HTTPS；服务间可叠加 mTLS |
| 媒体类型 | 请求与响应使用 `application/json`；文件上传使用 `multipart/form-data` 或预签名直传 |
| 字段命名 | JSON 使用 `camelCase`；枚举值使用大写下划线 |
| ID | 对外为不透明字符串，推荐 UUIDv7；客户端不得解析 ID 结构 |
| 时间 | RFC 3339 UTC，例如 `2026-07-18T04:00:00Z` |
| 金额/精度值 | 使用字符串或“最小货币单位整数 + currency”，禁止二进制浮点 |
| 空值 | 未提供字段与显式 `null` 含义不同；PATCH 仅更新已出现字段 |
| 未知字段 | 请求默认拒绝未知字段；响应允许新增字段，客户端必须忽略不识别字段 |
| 删除 | 默认逻辑删除或停用；审计事实资源不提供删除 API |

### 2.2 身份、租户与授权

| 项目 | 契约 |
|---|---|
| 用户认证 | 企业 OIDC Authorization Code + PKCE；API Bearer Token 必须验证 issuer、audience、签名、时效，并包含稳定 subject 与当前租户/角色或组声明 |
| 服务身份 | 使用独立的短期服务凭证，不冒充终端用户；通过 `actorType=SERVICE` 留痕 |
| 租户绑定 | 当前部署固定绑定一个租户；Token 租户声明必须与部署租户一致，API 不提供运行时租户切换 |
| 权限模型 | 角色提供基础权限，资源归属、工单状态、工具策略和第三方审批事实提供附加约束 |
| 越权隐藏 | 对无权感知其存在的资源返回 `404 RESOURCE_NOT_FOUND`；对已知资源但动作无权限返回 `403 PERMISSION_DENIED` |
| 管理面 | 配置、Connector、工具策略和知识发布接口要求对应管理角色；审计人员默认只读 |

推荐权限域：`ticket.read/write/assign/transition`、`agent.run/cancel`、`knowledge.manage/publish/retrieve`、`connector.manage/sync`、`tool.policy.manage/execute`、`approval.read/refresh`、`audit.read`、`config.manage`。审批决定权限不属于本平台，由第三方审批系统管理。

### 2.3 通用请求头与响应头

| Header | 方向 | 必填条件 | 说明 |
|---|---|---|---|
| `Authorization` | 请求 | 受保护接口 | Bearer 身份凭证 |
| `X-Request-Id` | 双向 | 否 | 客户端可提供；服务端始终返回，格式非法时重建 |
| `traceparent` | 双向 | 否 | W3C Trace Context；向 Agent 与工具执行链路传播 |
| `Idempotency-Key` | 请求 | 所有创建/命令型写请求 | 1～128 个可打印字符；租户和路由共同构成作用域 |
| `If-Match` | 请求 | 更新并发敏感资源 | 值为上次读取的 ETag；不匹配返回 412 |
| `ETag` | 响应 | 可变单资源 | 与资源版本绑定 |
| `Retry-After` | 响应 | 429/503 或异步轮询 | 秒数或 HTTP 日期 |
| `Location` | 响应 | 201/202 | 新资源或异步运行资源的地址 |

### 2.4 响应结构与 HTTP 语义

成功响应顶层包含 `data`，可选 `meta`；错误响应顶层包含 `error`。列表的 `data` 为数组，分页信息位于 `meta.page`。`204` 不返回响应体。

| 场景 | 状态码 | 契约 |
|---|---:|---|
| 同步创建完成 | 201 | 返回资源和 `Location` |
| 异步任务已受理 | 202 | 返回 Agent Run、同步任务、解析任务或执行记录，不暗示最终成功 |
| 查询/更新成功 | 200 | 返回当前资源表示 |
| 删除/停用完成且无正文 | 204 | 重复调用按幂等规则处理 |
| 请求字段或格式错误 | 400 | `VALIDATION_FAILED`，包含字段级详情 |
| 未认证/凭证无效 | 401 | 不泄露凭证校验内部原因 |
| 无权限 | 403 | 主体已认证但动作不允许 |
| 资源不存在 | 404 | 包含被隐藏的越权资源 |
| 状态或幂等冲突 | 409 | 返回领域错误码和当前状态摘要 |
| 乐观锁失败 | 412 | 客户端重新读取资源后再决策 |
| 语义正确但不可处理 | 422 | Schema 合法但业务语义无效 |
| 限流 | 429 | 返回 `Retry-After` |
| 未知内部错误 | 500 | 只暴露稳定错误码和 `requestId` |
| 暂时不可用 | 503 | 可注明是否建议重试；不承诺写操作未发生 |

### 2.5 分页、过滤与排序

列表接口统一使用游标分页：

| 参数 | 规则 |
|---|---|
| `pageSize` | 默认 20，最大 100 |
| `pageToken` | 服务端签名的不透明游标；绑定租户、筛选条件和排序，客户端不得修改 |
| `sort` | `field` 或 `-field`；每个端点只接受白名单字段 |
| `filter[...]` | 资源级白名单过滤；时间区间使用 `filter[createdFrom]` / `filter[createdTo]` |
| `q` | 人类可读文本搜索；不等同于 RAG 检索 |

`meta.page` 至少返回 `pageSize`、`nextPageToken` 和 `hasMore`。默认排序必须包含唯一 ID 作为最后的稳定排序键，避免相同时间戳造成重复或漏项。不保证高频写入期间的总数实时精确；需要总数时显式返回 `estimatedTotal` 或受限的 `total`。

### 2.6 幂等、并发与异步操作

1. 服务端以“租户 + 主体 + HTTP 方法 + 规范化路由 + Idempotency-Key”识别同一次请求，并保存请求指纹。
2. 相同键与相同指纹返回首次响应；相同键但指纹不同返回 `409 IDEMPOTENCY_KEY_REUSED`。
3. API 侧幂等记录建议至少保留 24 小时；工具写执行的幂等记录按下游可证明的业务窗口保留，且不得短于执行记录保留期内的自动恢复窗口。
4. `Idempotency-Key` 防止重复受理，不替代业务唯一约束。客户端超时后应先按返回的资源 ID或幂等键查询，不盲目换键重试。
5. 工单、配置、Connector、工具策略等并发敏感资源使用 `version` 和 ETag。缺失必需的 `If-Match` 返回 `428 PRECONDITION_REQUIRED`。
6. 超过交互式超时阈值的工作返回 `202` 和可轮询资源；轮询 GET 本身不得推进业务状态。

### 2.7 错误对象

| 字段 | 类型 | 必填 | 说明 |
|---|---|---:|---|
| `code` | string | 是 | 稳定、可供客户端分支判断的错误码 |
| `message` | string | 是 | 面向用户的安全描述，可本地化 |
| `requestId` | string | 是 | 支持定位服务端日志 |
| `retryable` | boolean | 是 | 仅表示请求是否可能安全重试；写操作结果未知时必须为 false |
| `details` | object | 否 | 字段错误、当前状态、允许迁移等结构化上下文，不含 Secret |

通用错误码：

| 错误码 | HTTP | 适用场景 |
|---|---:|---|
| `VALIDATION_FAILED` | 400 | 字段格式、枚举、未知字段或组合校验失败 |
| `AUTHENTICATION_REQUIRED` / `TOKEN_INVALID` | 401 | 缺少或无效凭证 |
| `PERMISSION_DENIED` | 403 | 权限不足 |
| `RESOURCE_NOT_FOUND` | 404 | 不存在或应隐藏的资源 |
| `RESOURCE_CONFLICT` | 409 | 唯一性或当前状态冲突 |
| `IDEMPOTENCY_KEY_REUSED` | 409 | 相同幂等键对应不同请求 |
| `INVALID_STATE_TRANSITION` | 409 | 工单或运行状态迁移非法 |
| `APPROVAL_REQUIRED` | 409 | 试图越过审批直接执行 |
| `APPROVAL_EXPIRED` / `APPROVAL_STALE` | 409 | 审批超时或工具/参数版本已变化 |
| `APPROVAL_QUERY_FAILED` | 409 | 第三方审批查询不可用、状态未知、证据不完整或绑定不一致；执行保持阻断 |
| `TOOL_VERSION_STALE` | 409 | 请求工具版本不属于运行快照 |
| `EMBEDDING_INDEX_MISMATCH` | 409 | Profile、维度或索引版本不兼容 |
| `PRECONDITION_REQUIRED` | 428 | 缺少 `If-Match` |
| `VERSION_CONFLICT` | 412 | ETag 不匹配 |
| `SCHEMA_VALIDATION_FAILED` | 422 | 工具输入/输出或 ActionPlan 不符合 Schema |
| `FILE_REJECTED` | 422 | MIME、签名、大小、页数或安全扫描不通过 |
| `RATE_LIMITED` | 429 | 超过租户、主体或外部依赖配额 |
| `DEPENDENCY_UNAVAILABLE` | 503 | 模型、解析器或 Connector 暂不可用 |
| `EXECUTION_REPLAY_UNSAFE` | 409 | 客户端试图重放或普通重试 `UNKNOWN` 写执行；必须走核对流程 |

写请求已被平台受理后，即使第三方结果不确定，也返回 `200/202` 的 `ToolExecution` 资源并令 `status=UNKNOWN`、`retryable=false`，不得返回可能被客户端、网关或 Service Mesh 自动重试的 503。只有平台能够证明请求尚未受理/发送时，依赖不可用才可使用 503；调用链需显式关闭非幂等写请求的基础设施自动重试。

## 3. REST 资源契约

除公开健康检查外，下列路径均相对 `/api/v1`，并受身份、租户和 RBAC 约束。

### 3.1 当前身份与租户

| 方法 | 路径 | 用途 | 关键约束 |
|---|---|---|---|
| GET | `/me` | 获取当前主体、当前物理租户和有效权限 | 不返回令牌或 Secret；Token 租户与部署不一致时认证失败 |
| GET | `/tenant` | 获取当前部署租户的非敏感信息 | 不提供租户列表或运行时切换能力 |

### 3.2 工单、消息与事件

| 方法 | 路径 | 用途 | 关键约束 |
|---|---|---|---|
| POST | `/tickets` | 创建 `OPEN` 工单 | 必须携带幂等键；创建者来自身份上下文 |
| GET | `/tickets` | 筛选工单 | 支持 status、priority、assigneeId、category、更新时间和 `q` |
| GET | `/tickets/{ticketId}` | 获取工单摘要与当前状态 | 可用 `include=latestPlan,stats`，不默认展开大时间线 |
| PATCH | `/tickets/{ticketId}` | 修改标题、优先级、类别、受理人等 | `If-Match`；不能直接修改状态 |
| POST | `/tickets/{ticketId}/transitions` | 执行工单状态迁移 | 请求含 `toStatus`、`reason`；状态机校验并追加事件 |
| POST | `/tickets/{ticketId}/messages` | 添加用户消息、内部备注或处理人员回复 | `visibility` 与 `authorType` 由权限限制 |
| GET | `/tickets/{ticketId}/messages` | 分页读取消息 | 默认按 `sequence` 升序；内部备注对提单用户隐藏 |
| GET | `/tickets/{ticketId}/events` | 读取只追加事件时间线 | 只读；按 `sequence` 稳定排序 |
| POST | `/tickets/{ticketId}/attachments` | 创建上传会话或登记附件 | 先校验配额、文件类型和预期哈希 |
| GET | `/tickets/{ticketId}/attachments/{attachmentId}` | 读取附件元数据或短期下载地址 | 下载地址短期有效且受权限控制 |
| DELETE | `/tickets/{ticketId}/attachments/{attachmentId}` | 删除未被运行引用的附件 | 已形成审计证据时仅停用/隐藏 |

工单创建/更新关键字段：

| 字段 | 类型 | 必填 | 约束 |
|---|---|---:|---|
| `title` | string | 创建时是 | 1～200 字符 |
| `description` | string | 创建时是 | 1～20,000 字符；按不可信内容处理 |
| `category` | string | 否 | 租户配置字典值 |
| `priority` | enum | 是 | `LOW/MEDIUM/HIGH/URGENT` |
| `assigneeId` | ID | 否 | 必须是当前租户中具备处理权限的成员 |
| `queueId` / `teamId` | ID | 否 | 可先进入一个团队队列，再分配单一当前责任人；二者必须属于同租户且有工单处理权限 |
| `externalReferences` | object[] | 否 | `{type,value,displayValue?}`；租户内按类型和值建受控索引，敏感值按字段策略脱敏 |
| `labels` | string[] | 否 | 去重、单值长度和总数受限 |
| `customFields` | object | 否 | 按租户发布的字段 Schema 校验 |

工单响应除上述字段外返回 `id`、`tenantId`、`status`、`requesterId`、`version`、`createdAt`、`updatedAt`、可选 `resolvedAt/closedAt`。

消息关键字段：

| 字段 | 类型 | 说明 |
|---|---|---|
| `messageType` | enum | `USER_MESSAGE/STAFF_REPLY/INTERNAL_NOTE/AGENT_MESSAGE/SYSTEM_NOTICE` |
| `visibility` | enum | `REQUESTER_VISIBLE/INTERNAL`；Agent 不可自行扩大可见范围 |
| `content` | string | 原始展示文本；渲染时转义，进入模型前执行内容边界处理 |
| `attachmentIds` | ID[] | 必须属于同一租户和工单 |
| `replyToMessageId` | ID | 可选，必须引用同一工单的可见消息 |
| 响应只读字段 | - | `id/sequence/authorType/authorId/createdAt/redactionState` |

工单状态必须遵循需求规格中的迁移表。`CLOSED` 为终态；重开 `RESOLVED` 必须迁移到 `TRIAGING` 并记录原因。

### 3.3 Agent Run、计划、Checkpoint 与引用

| 方法 | 路径 | 用途 | 关键约束 |
|---|---|---|---|
| POST | `/tickets/{ticketId}/agent-runs` | 启动一次 Agent Run | 202；冻结运行快照；同一工单并发数受限 |
| GET | `/agent-runs` | 跨工单查询运行 | 支持 ticketId、status、时间和触发者过滤 |
| GET | `/agent-runs/{runId}` | 获取运行状态、绑定版本和耗用摘要 | 不默认返回完整 Prompt 或敏感工具输出 |
| POST | `/agent-runs/{runId}/cancel` | 请求取消尚未完成的运行 | 取消是协作式；已发生的副作用不回滚 |
| POST | `/agent-runs/{runId}/resume` | 从待信息、待审批或可恢复 Checkpoint 继续 | 必须校验审批/消息/快照前置条件 |
| GET | `/agent-runs/{runId}/plan` | 获取结构化 ActionPlan 快照 | 返回计划版本与内容哈希 |
| GET | `/agent-runs/{runId}/checkpoints` | 查看阶段 Checkpoint | 仅处理人员、管理员和审计人员 |
| GET | `/agent-runs/{runId}/citations` | 获取知识引用 | 每条引用绑定文档版本、页码/片段和知识库版本 |

启动请求关键字段：

| 字段 | 类型 | 必填 | 说明 |
|---|---|---:|---|
| `trigger` | enum | 是 | `USER_REQUEST/STAFF_REQUEST/AUTOMATION/RETRY` |
| `knowledgeBaseIds` | ID[] | 否 | 必须可访问；为空时使用租户发布的默认集合 |
| `promptVersionId` | ID | 否 | 管理员可显式指定；普通用户使用活动版本 |
| `messageId` | ID | 否 | 作为本次运行的新增上下文锚点 |
| `maxActions` | integer | 否 | 受租户硬上限约束，不能扩大策略权限 |

运行响应关键字段：`id`、`ticketId`、`status`、`phase`、`triggeredBy`、`promptVersionId`、`knowledgeSnapshotId`、`toolCatalogSnapshotId`、`policySnapshotId`、`checkpointVersion`、`startedAt`、`completedAt`、`usageSummary`、`failure`。

`AgentRun.status`：

| 状态 | 含义 | 允许的主要后继 |
|---|---|---|
| `QUEUED` | 已受理，等待 Worker | `RUNNING/CANCELLED/FAILED` |
| `RUNNING` | 正在执行无待决步骤 | `WAITING_INFO/WAITING_APPROVAL/SUCCEEDED/FAILED/CANCELLING` |
| `WAITING_INFO` | 缺少用户或处理人员信息 | `QUEUED/CANCELLED` |
| `WAITING_APPROVAL` | 存在待决审批 | `QUEUED/REJECTED/CANCELLED` |
| `CANCELLING` | 已请求取消，等待安全点 | `CANCELLED/SUCCEEDED/FAILED` |
| `SUCCEEDED` | 已生成可验证结果 | 终态 |
| `FAILED` | 运行失败，可人工处理 | 可通过新运行重试，不改写旧运行 |
| `REJECTED` | 必需动作被拒绝 | 终态 |
| `CANCELLED` | 在安全点停止 | 终态 |

ActionPlan 最少包含 `intent`、`missingInformation[]`、`reasoningSummary`、`actions[]`、`expectedOutcome`、`citations[]` 和 `schemaVersion`。`reasoningSummary` 是可审计的简要依据，不保存或暴露模型私有思维链。每个 action 绑定 `toolVersionId`、参数摘要、风险、审批模式、预期结果和依赖动作 ID。

### 3.4 知识库、版本与文档

新部署的 `/knowledge-bases` 返回空集合，不通过数据库种子、部署包或对象存储快照预置业务知识。所有生产知识库都必须由部署后的授权知识管理员通过以下 API 创建，并从上传 PDF 形成可审计的版本链。

| 方法 | 路径 | 用途 | 关键约束 |
|---|---|---|---|
| POST | `/knowledge-bases` | 创建知识库 | 名称在租户内唯一 |
| GET | `/knowledge-bases` | 查询知识库 | 支持 status、ownerId、更新时间 |
| GET | `/knowledge-bases/{knowledgeBaseId}` | 获取知识库及活动版本摘要 | 不默认展开文档列表 |
| PATCH | `/knowledge-bases/{knowledgeBaseId}` | 更新名称、描述和访问策略 | `If-Match`；不直接替换活动版本 |
| POST | `/knowledge-bases/{knowledgeBaseId}/versions` | 创建草稿版本 | 可基于指定版本派生 |
| GET | `/knowledge-bases/{knowledgeBaseId}/versions` | 查询版本历史 | 历史版本只读 |
| POST | `/knowledge-bases/{knowledgeBaseId}/versions/{versionId}/publish` | 发布已验证版本 | 原子切换活动版本；保留旧版本供历史引用 |
| POST | `/knowledge-bases/{knowledgeBaseId}/versions/{versionId}/rebuild` | 使用指定 Embedding/Profile 重建 | 202；产生新索引构建，不覆盖旧向量 |
| POST | `/knowledge-bases/{knowledgeBaseId}/documents` | 创建上传会话或登记文档 | 文件校验后异步解析/索引；内容哈希去重 |
| GET | `/knowledge-bases/{knowledgeBaseId}/documents` | 查询文档 | 支持 processingStatus、enabled、hash、文件名 |
| GET | `/documents/{documentId}` | 获取文档及当前版本处理状态 | 下载权限与知识读取权限分离 |
| POST | `/documents/{documentId}/versions` | 上传替换内容形成新版本 | 旧版本不被原地覆盖 |
| POST | `/documents/{documentId}/reprocess` | 以新 Parser Profile 重新解析 | 202；形成新文档版本或处理尝试 |
| POST | `/documents/{documentId}/rebuild-embedding` | 以目标 Embedding Profile 重新向量化 | 202；只写入新的待验证索引版本，不混写或覆盖活动索引 |
| POST | `/documents/{documentId}/enable` | 重新允许文档进入后续知识库版本 | 不自动发布；仍需构建、验证和版本切换 |
| POST | `/documents/{documentId}/disable` | 停止进入后续活动版本 | 不破坏历史 Run 引用 |
| GET | `/documents/{documentId}/processing-runs` | 查询解析、切块、Embedding 阶段进度 | 错误信息需脱敏且可诊断 |

知识库与版本关键字段：

| 资源 | 字段 | 说明 |
|---|---|---|
| KnowledgeBase | `name/description/status/accessPolicy/activeVersionId/version` | `status=ACTIVE/DISABLED/DELETING` |
| KnowledgeBaseVersion | `versionNumber/status/documentSetHash/parserProfileId/embeddingProfileId/indexVersionId/publishedAt` | `DRAFT/BUILDING/VALIDATING/READY/ACTIVE/FAILED/RETIRED` |
| KnowledgeDocument | `fileName/mediaType/sizeBytes/contentHash/enabled/currentVersionId` | 逻辑文档身份；内容变化形成 DocumentVersion |
| DocumentVersion | `storageObjectId/contentHash/parserProfileId/status/qualityReviewStatus/indexCompatibilityStatus/pageCount/chunkCount/errorSummary` | 生命周期只表达文档版本是否已接收、可用、失败或停用；解析/索引阶段由 Processing Run 表达，质量复核和索引兼容分别建模 |

上传会话响应至少返回 `uploadSessionId`、`targetType`、`provisionalTargetId`（例如待确认的 `documentId/attachmentId/contractArtifactId`）、`uploadMode`、`uploadUrl`（如适用）、`requiredHeaders`、`expiresAt` 和 `maxSizeBytes`。后续查询、确认和放弃一律使用 `uploadSessionId`，正式目标只在确认成功后可被其他业务资源引用。

完成直传后必须有服务端确认步骤，并根据 `targetType` 使用版本化校验策略，而不是把所有对象当作 PDF：知识文档 PDF 硬上限为 100 MB/10,000 页，并校验大小、哈希、MIME、PDF magic/signature、页数上限和安全扫描；工单附件按其允许类型校验 MIME/magic、大小和扫描；OpenAPI 导入允许 JSON/YAML，Proto 导入允许 `.proto` 或 descriptor，并执行相应 Schema/语法解析和安全扫描。客户端声明不作为事实，类型声明与服务端观测不一致时拒绝确认。

### 3.5 检索与引用

| 方法 | 路径 | 用途 | 关键约束 |
|---|---|---|---|
| POST | `/retrieval-queries` | 面向管理调试或受控业务调用执行 RAG 检索 | 租户/知识库过滤先于向量召回；记录所用快照 |
| GET | `/retrieval-queries/{queryId}` | 获取检索结果与诊断摘要 | 原始 query 和命中内容按权限脱敏 |
| GET | `/citations/{citationId}` | 解析稳定引用 | 返回历史版本片段；无权访问时隐藏资源 |

检索请求字段：

| 字段 | 类型 | 必填 | 约束 |
|---|---|---:|---|
| `query` | string | 是 | 1～4,000 字符 |
| `knowledgeBaseIds` | ID[] | 是 | 1～20 个，必须属于同一租户且可访问 |
| `versionSelection` | object | 否 | 默认各知识库活动版本；Agent Run 必须使用其冻结快照 |
| `topK` | integer | 否 | 默认 10，最大 50 |
| `minScore` | decimal | 否 | 仅在所用评分模型定义域内解释 |
| `filters` | object | 否 | 文档、标签、语言、发布日期等白名单元数据 |
| `rerank` | boolean | 否 | 启用时响应记录 reranker 版本 |

检索响应返回 `queryId`、`snapshotId`、`embeddingProfileId`、`indexVersionId`、`hits[]`、`latencyMs`。每个 hit 至少含 `citationId`、`documentId`、`documentVersionId`、`knowledgeBaseVersionId`、`chunkId`、`pageFrom/pageTo`、`headingPath`、`excerpt`、`score`、可选 `rerankScore`。分数仅可在同一次检索和同一评分配置中比较。

### 3.6 Connector 与同步

| 方法 | 路径 | 用途 | 关键约束 |
|---|---|---|---|
| POST | `/connectors` | 创建 Connector | 只保存 `secretRef`，不接收/回显明文 Secret |
| GET | `/connectors` | 查询 Connector | 支持 type、status、healthStatus |
| GET | `/connectors/{connectorId}` | 获取配置和最新健康/同步摘要 | URL 可按权限脱敏 |
| PATCH | `/connectors/{connectorId}` | 更新非敏感配置或 Secret 引用 | 仅 DRAFT/DISABLED 可编辑；`If-Match`；地址重新执行安全校验 |
| POST | `/connectors/{connectorId}/tests` | 启动连通性、认证和协议测试 | 202；不把完整响应体写入审计 |
| GET | `/connector-tests/{testId}` | 查询测试结果 | 返回阶段、耗时和脱敏错误 |
| POST | `/connectors/{connectorId}/activate` | 激活已就绪 Connector | 仅 READY；MCP/HTTP 需成功测试及活动快照；MVP 对 GRPC 固定拒绝 |
| POST | `/connectors/{connectorId}/disable` | 停止进入新运行和新同步 | 实时执行网关生效；历史快照仍可审计 |
| POST | `/connectors/{connectorId}/retire` | 退役无活动依赖的 Connector | RETIRED 只读，不物理删除历史定义 |
| POST | `/connectors/{connectorId}/syncs` | 同步工具目录 | 202；成功后生成候选快照，不自动扩大权限 |
| GET | `/connectors/{connectorId}/syncs` | 查询同步历史 | 包含新增/变更/移除数量和定义哈希 |
| GET | `/connectors/{connectorId}/snapshots` | 查询工具目录快照 | 历史快照只读 |
| GET | `/connector-snapshots/{snapshotId}` | 查看候选快照、差异、校验和工具审核状态 | 不返回下游凭证或未脱敏原始定义 |
| PATCH | `/connector-snapshots/{snapshotId}/tool-candidates/{candidateId}` | 审核名称、映射、副作用与幂等能力 | 仅 DRAFT；`If-Match`；记录 reviewer 与证据 |
| POST | `/connector-snapshots/{snapshotId}/publish` | 发布审核通过的快照 | 所有候选有处理结论；MCP/HTTP 可发布，MVP gRPC 禁止发布 |
| POST | `/connector-snapshots/{snapshotId}/reject` | 拒绝候选快照 | 记录原因，不改变活动快照 |
| POST | `/connectors/{connectorId}/contract-artifacts` | 为 OpenAPI/Proto 文件创建上传会话 | 返回 uploadSessionId 与 provisional contractArtifactId；按契约类型设置校验策略 |
| POST | `/connectors/{connectorId}/contract-imports` | 导入 OpenAPI、手工 Schema 或 Proto Descriptor | 202；类型为 `OPENAPI/MANUAL_SCHEMA/PROTO_DESCRIPTOR`；导入只生成候选，不自动发布 |
| GET | `/contract-imports/{importId}` | 查询解析、校验和候选生成结果 | 错误脱敏，可下载受控差异报告 |
| POST | `/connectors/{connectorId}/emergency-disable` | 紧急停用 Connector/全部工具 | 实时优先于 Run Snapshot 和已有审批；需高权限与原因 |

Connector 关键字段：

| 字段 | 类型 | 说明 |
|---|---|---|
| `name` | string | 租户内唯一，1～100 字符 |
| `type` | enum | `MCP_STREAMABLE_HTTP/HTTP/GRPC`；MVP 中 `GRPC` 只能保持 DRAFT，不可启用/发布/调用 |
| `baseUrl` | string | 管理配置；仅允许 HTTPS（开发例外需显式环境策略） |
| `allowedHosts` | string[] | 必须覆盖解析后的所有目标；防止重定向和 DNS 重绑定绕过 |
| `authType` | enum | `MTLS/OAUTH2_CLIENT_CREDENTIALS/JWT_ASSERTION/SERVICE_MESH/API_KEY_DEV_ONLY` |
| `secretRef` | string | Secret Provider 中的引用；响应只返回是否已配置 |
| `timeoutMs` | integer | 受平台上下限约束 |
| `status` | enum | `DRAFT/READY/ACTIVE/DISABLED/RETIRED`；测试成功可使 MCP/HTTP 从 DRAFT 进入 READY，GRPC 在 MVP 始终保持 DRAFT |
| 响应只读字段 | - | `id/version/healthStatus/lastCheckedAt/lastSyncAt/activeSnapshotId` |

Contract Import 请求包含 `sourceType`、`artifactRef` 或 `manualTools[]`、`selectionPolicy` 和 `mappingOptions`。OpenAPI/Proto 文件必须先通过上传会话和安全扫描；远程契约 URL 默认不允许，若启用只能位于 Connector 已批准主机并重新执行 SSRF 校验。HTTP 候选工具逐项冻结 method、pathTemplate、path/query/body 映射、input/outputSchema 和版本化 `approvalContract`；模型永远不能修改 method、Base URL、认证或审批入口。Proto 候选保存 package/service/method 与 JSON 映射，但 MVP 发布命令必须拒绝 GRPC Snapshot。

Connector 生命周期为 `DRAFT → READY → ACTIVE → DISABLED → READY/RETIRED`：成功的 MCP/HTTP 连通性和协议测试可把 DRAFT 标记为 READY；activate 还要求已审核的活动快照；DISABLED 恢复前必须重新测试。RETIRED 不可恢复，只能复制为新 Connector。GRPC 在 MVP 仅允许导入和静态映射校验，任何测试、activate、publish 或调用命令都返回 `FEATURE_NOT_AVAILABLE`，因此可被数据模型明确保存为 DRAFT，而不是用 `enabled=false` 猜测。

### 3.7 Tool、版本、策略与执行

每个 Agent Run 的工具目录在企业 OIDC 认证后构建：第三方返回当前主体允许调用的工具集合，平台再按固定租户部署、RBAC、工单状态、风险和紧急停用规则过滤，最终交集被冻结为 Tool Catalog Snapshot。平台不向第三方透传通用用户 OIDC Token，只使用 Connector 服务身份和最小 actor reference。

| 方法 | 路径 | 用途 | 关键约束 |
|---|---|---|---|
| GET | `/tools` | 查询当前可见工具目录 | 在返回模型或用户前执行租户、角色和策略过滤 |
| GET | `/tools/{toolId}` | 获取逻辑工具与活动版本摘要 | 不返回下游凭证或未审核路由细节 |
| GET | `/tools/{toolId}/versions` | 查询不可变定义版本 | 输入/输出 Schema、定义哈希和来源快照可追溯 |
| POST | `/agent-runs/{runId}/tool-searches` | 在 Run 冻结且授权的 Tool Catalog Snapshot 中搜索候选 | 仅返回名称、摘要和版本引用，不扩大目录权限 |
| GET | `/agent-runs/{runId}/tools/{toolVersionId}` | 查看候选工具完整 Schema 后再规划执行 | toolVersionId 必须属于该 Run Snapshot；访问审计 |
| GET | `/tools/{toolId}/policy` | 获取当前工具策略 | 需要管理或审计权限 |
| PUT | `/tools/{toolId}/policy` | 创建新的策略版本并激活 | `If-Match`；策略变更不修改运行中快照 |
| POST | `/tools/{toolId}/activate` | 激活已审核和测试通过的 Tool | Connector ACTIVE 且存在可发布版本；重新执行权限/策略校验 |
| POST | `/tools/{toolId}/disable` | 常规停用 Tool | 不进入新目录；历史 Run 引用保持可解释 |
| POST | `/tools/{toolId}/retire` | 退役无活动依赖的 Tool | RETIRED 只读 |
| POST | `/tools/{toolId}/emergency-disable` | 仅隔离一个危险 Tool | 要求原因；实时优先于快照和已有审批；使待执行调用拒绝 |
| POST | `/tools/{toolId}/emergency-reviews` | 提交停用后的根因、影响和恢复建议 | 复核结论独立审计，不自动恢复 |
| POST | `/tools/{toolId}/restore` | 复核通过后恢复到 READY | 要求已批准的 emergency review、Connector ACTIVE，并重新测试后再 activate |
| POST | `/tool-executions` | 人工或受信编排器提交工具执行候选 | 必须绑定 ticketId、runId 或人工操作原因 |
| GET | `/tool-executions` | 查询执行记录 | 支持 ticketId、runId、toolId、status 和时间 |
| GET | `/tool-executions/{executionId}` | 获取状态、脱敏输入输出和重试/核对信息 | 审计事实只读 |
| POST | `/tool-executions/{executionId}/reconcile` | 对 `UNKNOWN` 执行发起查询型核对 | 不得简单重放原写请求 |
| POST | `/tool-executions/{executionId}/cancel` | 请求取消尚未发出的或下游支持取消的操作 | 不保证撤销已发生副作用 |

Tool 生命周期为 `DISCOVERED → DRAFT → TESTING → READY → ACTIVE → DISABLED/RETIRED`。同步只产生 DISCOVERED 候选；平台审核副作用、幂等证据和契约后才可 READY/ACTIVE。普通 DISABLED 恢复也需重新测试；紧急停用额外冻结未开始执行的调用，只有 emergency review 通过后才可 restore 到 READY。RETIRED 不可恢复。

Tool Definition/Policy 关键字段：

| 类别 | 字段 | 说明 |
|---|---|---|
| 逻辑工具 | `platformName/displayName/description/connectorId/status/emergencyDisabledAt` | `platformName=connectorId.toolName`，租户内唯一；状态与紧急隔离事实可独立审计 |
| 工具版本 | `sourceName/inputSchema/outputSchema/definitionHash/sourceSnapshotId/effectType/idempotencyCapability/approvalContract/evidenceRef/reviewedBy/createdAt` | 不可变；effect/idempotency 需平台审核，版本化 `approvalContract` 是第三方审批要求的权威来源 |
| 策略版本 | `riskLevel/minApprovalMode/allowedRoleIds/allowedTicketStatuses/timeoutMs/retryPolicy/resultAllowlist/maxResultBytes` | 平台只可把第三方 `AUTO` 加严为 `REQUIRED/DENY` 或把 `REQUIRED` 加严为 `DENY`；MVP 中 `CRITICAL` 必须 `DENY` |
| 重试策略 | `maxAttempts/backoff/idempotencyVerified/retryableConditions` | 写操作仅在下游声明且验证幂等后才允许自动重试 |

执行创建字段：

| 字段 | 必填 | 约束 |
|---|---:|---|
| `toolVersionId` | 是 | 必须属于 Agent Run 的工具快照；人工执行绑定当前已发布版本 |
| `ticketId` | 是 | 当前租户内可访问工单，状态必须满足策略 |
| `agentRunId` | Agent 发起时是 | 人工发起时用 `initiatedBy=HUMAN` 和 `reason` 替代 |
| `arguments` | 是 | 按冻结的 inputSchema 校验；敏感字段以摘要/密文引用保存 |
| `reason` | 是 | 面向审批与审计的简要理由 |
| `expectedEffect` | 写操作是 | 对副作用的可读描述 |

执行响应返回 `id/executionKey/toolVersionId/policyVersionId/status/riskLevel/approvalId/externalApprovalId/attemptCount/idempotencyKey/startedAt/completedAt/resultSummary/error/traceId`。

`ToolExecution.status`：`PENDING_POLICY/WAITING_APPROVAL/READY/EXECUTING/SUCCEEDED/FAILED/UNKNOWN/REJECTED/CANCELLED`。`UNKNOWN` 只能通过可信查询核对或人工裁决转为 `SUCCEEDED/FAILED`；任何裁决都必须追加审计事件。

### 3.8 审批

| 方法 | 路径 | 用途 | 关键约束 |
|---|---|---|---|
| GET | `/approvals` | 查询第三方审批镜像和历史 | 支持 status、ticketId、riskLevel、externalApprovalId、到期时间；不是本地待办箱 |
| GET | `/approvals/{approvalId}` | 获取参数摘要、影响、依据、绑定和最近查询证据 | 敏感参数脱敏；展示与实际执行使用同一参数哈希 |
| POST | `/approvals/{approvalId}/refresh` | 请求立即查询第三方审批状态 | 202；幂等；只触发查询，不接受客户端提交决定或状态 |

平台创建候选执行时按第三方 `approvalContract` 提交审批并保存 `externalApprovalId`。提交内容至少绑定 `executionId/toolVersionId/argumentHash/actorRef/tenantRef/ticketId/idempotencyKey`；第三方返回的 Token、Cookie 或完整敏感正文不得持久化。

审批镜像字段至少包含 `id/executionId/provider/externalApprovalId/status/toolVersionId/argumentHash/actorRef/tenantId/ticketId/submittedAt/lastQueriedAt/expiresAt/decisionActorSummary/decisionCommentSummary/evidenceHash/queryError`。平台不提供批准、修改后批准或拒绝 API，避免形成第二事实源。

审批状态：`SUBMITTING/PENDING/APPROVED/REJECTED/EXPIRED/CANCELLED/UNKNOWN/STALE`。第三方 Webhook 只能触发刷新；只有平台主动查询获得 `APPROVED`，且工具版本、参数哈希、主体、租户和工单关键状态仍匹配，执行才能进入 `READY`。其他状态、查询失败或绑定变化均保持阻断；参数变化创建新执行并重新提交审批。

### 3.9 审计

| 方法 | 路径 | 用途 | 关键约束 |
|---|---|---|---|
| GET | `/audit-events` | 分页检索审计事件 | 仅审计角色；必须提供租户与时间范围 |
| GET | `/audit-events/{eventId}` | 获取单条事件和完整性元数据 | 不返回 Secret、原始令牌或未脱敏工具结果 |

审计导出统一使用第 3.13 节 `/exports` 资源并令 `exportType=AUDIT`，避免工单导出与审计导出形成两套不兼容契约。

审计事件字段：`id/tenantId/occurredAt/actorType/actorId/action/objectType/objectId/result/requestId/traceId/sourceIpHash/userAgentSummary/reason/changesBefore/changesAfter/sensitivity/integrityHash`。`changesBefore/After` 仅保存必要的安全摘要，机密字段固定记录为“已变更”而非值。

### 3.10 配置、模型、解析器与 Prompt

| 方法 | 路径 | 用途 | 关键约束 |
|---|---|---|---|
| GET | `/config/runtime` | 获取当前租户生效的非敏感配置摘要 | 显示来源层级和版本，不返回 Secret |
| GET | `/config/chat-profiles` | 查询 Chat Model Profile | 仅返回非敏感配置和 Secret 是否已配置 |
| POST | `/config/chat-profiles` | 创建 Chat Model Profile | 创建后为草稿；健康验证后才能激活 |
| GET | `/config/chat-profiles/{profileId}` | 查看 Chat Model Profile | 可查看历史版本，不能读取 Secret |
| PATCH | `/config/chat-profiles/{profileId}` | 更新草稿 Profile | 要求 ETag；已发布版本不可原地修改 |
| POST | `/config/chat-profiles/{profileId}/tests` | 测试模型连通性与结构化输出 | 202；测试 Prompt 不含真实工单数据 |
| POST | `/config/chat-profiles/{profileId}/activate` | 激活 Chat Profile | 原子切换；新 Agent Run 生效 |
| POST | `/config/chat-profiles/{profileId}/disable` | 禁止新 Agent Run 使用 | 历史 Run 仍可解析 Profile 版本 |
| POST | `/config/chat-profiles/{profileId}/retire` | 完成迁移后退役 | 无活动默认/运行依赖；只读保留 |
| POST | `/config/chat-profiles/{profileId}/clone` | 复制为新的 DRAFT | 不复制 Secret 值 |
| GET | `/config/embedding-profiles` | 查询 Embedding Profile | 返回兼容键、维度和活动状态 |
| POST | `/config/embedding-profiles` | 创建 Embedding Profile | MVP Provider 为 `OPENAI/OPENAI_COMPATIBLE/AZURE_OPENAI/OLLAMA/LOCAL_ONNX`；扩展 Adapter 可增加 Cohere、Voyage、Jina、DashScope |
| GET | `/config/embedding-profiles/{profileId}` | 查看当前配置、版本、绑定索引和非敏感诊断 | Secret 只返回是否已配置 |
| PATCH | `/config/embedding-profiles/{profileId}` | 更新 DRAFT Profile | `If-Match`；关键字段变化需 clone 新版本 |
| POST | `/config/embedding-profiles/{profileId}/tests` | 验证可用性和实际维度 | 维度与声明不符则不可激活 |
| GET | `/config/profile-tests/{testId}` | 查询任意模型/Parser Profile 测试 | 返回阶段、延迟、维度/能力和脱敏错误 |
| POST | `/config/profile-tests/{testId}/cancel` | 请求取消尚未完成的测试 | 只在安全点取消，不回滚已产生诊断 |
| POST | `/config/embedding-profiles/{profileId}/activate` | 设为新索引默认 Profile | 不修改已有索引；需要显式重建 |
| POST | `/config/embedding-profiles/{profileId}/disable` | 禁止新索引使用 | 历史索引仍可追溯 |
| POST | `/config/embedding-profiles/{profileId}/retire` | 完成迁移后退役 | 无活动绑定；保留历史元数据 |
| POST | `/config/embedding-profiles/{profileId}/clone` | 复制为新的 DRAFT | 不复制 Secret 值，只复制引用选择状态 |
| GET | `/config/parser-profiles` | 查询 Parser Profile | 返回解析类型、资源上限与活动状态 |
| POST | `/config/parser-profiles` | 创建 Parser Profile | `TIKA/DOCLING_HTTP`，含资源上限与 OCR 开关 |
| GET | `/config/parser-profiles/{profileId}` | 查看 Profile、版本、绑定和诊断 | 服务地址按权限脱敏 |
| PATCH | `/config/parser-profiles/{profileId}` | 更新 DRAFT Profile | `If-Match`；已发布版本不可原地修改 |
| POST | `/config/parser-profiles/{profileId}/tests` | 用短期测试 PDF 验证页、文本、表格/OCR 和质量 | 202；测试对象按短保留策略删除 |
| POST | `/config/parser-profiles/{profileId}/activate` | 激活 Parser Profile | 仅影响后续任务 |
| POST | `/config/parser-profiles/{profileId}/disable` | 禁止新任务使用 | 不修改历史解析结果 |
| POST | `/config/parser-profiles/{profileId}/retire` | 退役无活动绑定 Profile | 只读保留历史 |
| POST | `/config/parser-profiles/{profileId}/clone` | 复制为 DRAFT | 用于版本化修改 |
| GET | `/config/prompt-versions` | 查询 Prompt 版本 | 历史版本只读 |
| POST | `/config/prompt-versions` | 创建 DRAFT Prompt 版本 | 草稿可编辑；测试通过并发布后不可修改 |
| GET | `/config/prompt-versions/{promptVersionId}` | 查看内容、Schema、差异和绑定运行摘要 | 需 Prompt 管理权限；不暴露模型私有思维链 |
| PATCH | `/config/prompt-versions/{promptVersionId}` | 编辑 DRAFT Prompt | `If-Match`；READY/ACTIVE/RETIRED 不可编辑 |
| POST | `/config/prompt-versions/{promptVersionId}/tests` | 以合成样例评测结构化输出和安全策略 | 202 并返回 promptTestId；不使用真实工单或执行真实工具 |
| GET | `/config/prompt-tests/{promptTestId}` | 查询 Prompt 测试阶段、指标和脱敏失败样例 | 状态为 `QUEUED/RUNNING/SUCCEEDED/FAILED/CANCELLED`；返回评测策略版本 |
| POST | `/config/prompt-tests/{promptTestId}/cancel` | 请求取消未完成的 Prompt 测试 | 只在安全点取消，不改写已有测试事实 |
| POST | `/config/prompt-versions/{promptVersionId}/publish` | 将评测达标的 DRAFT 发布为 READY | 测试结果与内容哈希必须匹配；发布后不可编辑 |
| POST | `/config/prompt-versions/{promptVersionId}/activate` | 激活 READY Prompt 版本 | 仅影响新运行；原 ACTIVE 原子回到 READY，可作为回滚目标 |
| POST | `/config/prompt-versions/{promptVersionId}/retire` | 退役非活动 READY Prompt | RETIRED 不可重新激活；历史 Run 保留确切版本引用 |

配置 Profile 通用字段：`id/name/provider/status/configVersion/nonSecretConfig/secretConfigured/createdBy/createdAt/activatedAt`。`secretRef` 只允许写入、不回显；读取仅返回 `secretConfigured` 和可选的 Secret Provider 别名。

Embedding Profile 额外字段：`modelName/dimensions/distanceMetric/normalization/indexCompatibilityKey/evaluationPolicyVersion/evaluationResultRef`。兼容键至少由 provider、model、dimensions、距离度量、归一化和重要预处理版本共同决定，不能只比较维度。

Parser Profile 额外字段：`parserType/timeoutMs/maxFileSizeBytes/maxPages/ocrEnabled/languages/tableExtraction/remoteServiceRef/ocrScoreNormalizationVersion/qualityReviewThreshold/evaluationPolicyVersion`。远程解析器地址来自受控配置，文档内容不能改变目标主机；OCR 保存 Provider 原分与平台归一分，不跨规则版本直接比较。

三类 Profile 统一采用 `DRAFT/VALIDATING/READY/ACTIVE/DEGRADED/DISABLED/RETIRED`。只有 DRAFT 可编辑；测试产生独立 Test Run；activate/disable/retire/clone 均是审计命令，不使用 PATCH 伪造状态。

所有 Chat/Embedding/Parser 的 `POST .../tests` 均以 202 返回 `testId/status=QUEUED`，后续通过 `/config/profile-tests/{testId}` 查询；测试完成后只在测试事实和 Profile 验证摘要中写入结果，不能改写已发布配置。Prompt 测试同理使用独立 PromptTest；Prompt Version 在测试运行期间可投影为 TESTING，完成后回到 DRAFT，只有显式 publish 才进入 READY。

### 3.11 健康检查

| 方法 | 路径 | 用途 | 认证 |
|---|---|---|---|
| GET | `/health/live` | 进程存活，不探测外部依赖 | 可匿名，仅返回最小信息 |
| GET | `/health/ready` | 接受流量所需的核心依赖就绪 | 可匿名但不暴露依赖地址或凭证 |
| GET | `/operations/health` | 管理员查看模型、解析器、队列、Connector 聚合状态 | 必须管理员权限，结果脱敏；本路径相对统一前缀 `/api/v1` |

### 3.12 上传会话与文档诊断

| 方法 | 路径 | 用途 | 关键约束 |
|---|---|---|---|
| GET | `/upload-sessions/{uploadSessionId}` | 查询上传会话和服务端接收状态 | 只属于创建主体/目标资源授权范围；过期状态明确 |
| POST | `/upload-sessions/{uploadSessionId}/complete` | 完成预签名直传并请求服务端确认 | 幂等；按 targetType 的版本化策略校验类型/magic、大小、哈希、目标租户和安全扫描；仅 PDF 目标校验 PDF 签名 |
| POST | `/upload-sessions/{uploadSessionId}/abort` | 放弃未确认上传 | 仅删除临时对象；已确认对象需走资源停用流程 |
| GET | `/document-versions/{versionId}/pages` | 分页读取页级解析预览与表格摘要 | 字段 allowlist、脱敏；不返回原始解析器内部对象 |
| GET | `/document-versions/{versionId}/chunks` | 分页检查 Chunk、页码、标题路径和元数据 | 诊断权限；向量本身不返回浏览器 |
| GET | `/document-versions/{versionId}/download` | 获取短期原文件下载授权 | 下载权限独立校验，链接短期/一次性并审计 |
| POST | `/document-versions/{versionId}/quality-reviews` | 处理 NEEDS_REVIEW 文档质量 | 决定 `APPROVE/REJECT`、意见与抽检页；不改写解析产物 |
| GET | `/processing-runs/{runId}/diagnostics` | 获取阶段事件、质量分、警告和安全错误 | 返回安全诊断事件而非原始堆栈/Secret |
| GET | `/document-versions/{versionId}/citations` | 查询历史引用位置 | 只返回当前主体有权查看的工单/Run 摘要 |

UploadSession 状态为 `CREATED/UPLOADING/UPLOADED/VERIFYING/CONFIRMED/REJECTED/EXPIRED/ABORTED`。只有 `CONFIRMED` 的对象才可创建附件/文档版本；哈希或目标资源不一致返回 `FILE_REJECTED`，不能让客户端换声明绕过。

### 3.13 仪表盘、搜索、任务、通知与组织设置

| 方法 | 路径 | 用途 | 关键约束 |
|---|---|---|---|
| GET | `/dashboard/summary` | 返回当前角色可见的工单、审批、知识和连接器 KPI | 权限过滤后聚合，不泄露隐藏资源计数 |
| GET | `/dashboard/trends` | 返回指定时间窗趋势 | 仅支持白名单指标/粒度和最大时间范围 |
| POST | `/search-queries` | 跨工单、知识、工具等受控搜索 | 正文含 `q/types/pageToken`，避免敏感词进入 URL；详情同权，计数/高亮不泄露越权内容 |
| GET | `/search-queries/{searchId}` | 获取下一页/诊断摘要 | 短期保留；只能由同主体/授权管理员读取 |
| GET | `/operations` | 查询当前主体可见异步任务/Operation | 支持 type/status/objectId；统一任务中心来源 |
| GET | `/operations/{operationId}` | 查询阶段、进度、结果和建议动作 | 进度只显示可证实阶段，不伪造百分比 |
| GET | `/notifications` | 查询站内通知与邮件送达摘要 | 游标分页；支持 unread/type/objectId/deliveryState；不返回邮件服务凭证 |
| POST | `/notifications/{notificationId}/read` | 标记已读 | 幂等；不得影响业务对象状态 |
| POST | `/notifications/read-batch` | 批量标记已读 | 限制数量并逐项返回结果 |
| GET | `/me/preferences` | 获取个人时区、语言、通知和表格偏好 | 不包含组织安全策略 |
| PATCH | `/me/preferences` | 更新个人偏好 | `If-Match`；不能降低组织级安全要求 |
| GET | `/roles` | 查询租户角色 | 管理/审计权限；权限项来自受控字典 |
| POST | `/roles` | 创建租户角色草稿 | 管理权限；禁止自定义未知权限项 |
| GET | `/roles/{roleId}` | 查看角色、成员和影响摘要 | 按权限脱敏成员字段 |
| PATCH | `/roles/{roleId}` | 更新角色草稿 | `If-Match`；变更前展示受影响成员；关键角色需复核 |
| GET | `/identity-sources` | 查询企业 IdP/SCIM 来源与最近同步状态 | 只返回非敏感配置和健康摘要 |
| POST | `/identity-syncs` | 从配置好的 IdP/SCIM Adapter 发起用户与用户组同步 | 202；平台不管理企业密码或改写上游组 |
| GET | `/identity-syncs/{syncId}` | 查询同步差异、失败和完成状态 | 成员字段按管理权限脱敏 |
| GET | `/groups` | 查询 IdP 同步的只读用户组 | 支持名称、来源、状态；组名与成员关系以上游为准 |
| GET | `/groups/{groupId}` | 查看组成员和角色映射摘要 | 不允许通过本 API 修改上游组成员 |
| GET | `/group-role-mappings` | 查询 IdP 用户组到平台角色的映射 | 返回来源组、角色、对象范围和最近同步状态 |
| POST | `/group-role-mappings` | 创建用户组到平台角色的映射 | 不改写上游组成员；高权限映射需复核 |
| PATCH | `/group-role-mappings/{mappingId}` | 更新对象范围或角色映射 | `If-Match`；产生新授权版本并刷新有效权限 |
| DELETE | `/group-role-mappings/{mappingId}` | 停用组角色映射 | 不删除历史授权审计；不得移除最后管理员 |
| GET | `/memberships` | 查询租户成员关系 | 支持用户、角色和状态筛选 |
| POST | `/memberships` | 新增租户成员关系 | 不接受跨租户用户 ID；邀请/同步来源审计 |
| PATCH | `/memberships/{membershipId}` | 修改角色或停用成员 | `If-Match`；不能移除最后一个平台管理员 |
| GET | `/teams` | 查询工单团队 | 供分派和组织设置选择器使用 |
| POST | `/teams` | 创建平台内工单团队 | 成员必须是当前租户有效 Membership |
| PATCH | `/teams/{teamId}` | 更新团队成员策略或状态 | `If-Match`；停用前迁移开放工单 |
| GET | `/queues` | 查询工单队列 | 供建单、筛选和分派选择器使用 |
| POST | `/queues` | 创建平台内工单队列 | 名称租户内唯一 |
| PATCH | `/queues/{queueId}` | 更新队列路由或状态 | `If-Match`；停用前迁移开放工单 |
| GET | `/settings/{section}` | 获取组织设置分区与继承来源 | section 为 `security/network/notification/data-policy` 白名单 |
| PATCH | `/settings/{section}` | 原子更新一个设置分区 | `If-Match`；notification 分区的 MVP 外部渠道固定为 EMAIL；分区内任一校验失败则整体回滚 |
| POST | `/exports` | 创建工单/审计等统一导出任务 | 指定 exportType、scope、fields、purpose、timezone、watermarkPolicy；202 |
| GET | `/exports/{exportId}` | 查询导出状态与短期下载信息 | READY 后再次校验下载权限；链接短期/一次性，下载审计 |

导出请求字段至少包含 `exportType/scope/filters/fields/purpose/timezone/format/watermarkPolicy`；响应含 `status/rowCount/createdAt/expiresAt/downloadState`。水印包含租户、导出人、导出时间和导出 ID；导出文件到期删除，但创建、下载和过期事实保留。

Operation、Notification、Search 和 Export 的列表授权不能只检查“当前主体是记录接收者”。每次读取都要对 `objectType/objectId/objectRef` 指向的底层对象重新授权；权限已撤销时应隐藏该记录，或仅返回不含对象名称、摘要、计数和跳转链接的通用安全事件。下载 Export 时再次授权，避免旧通知或旧任务成为越权侧信道。

`PATCH /roles/{roleId}` 与 `PATCH /memberships/{membershipId}` 共享“事务完成后至少保留一名有效平台管理员”的不变量。实现必须在同一租户范围内串行化相关变更或使用等价数据库约束/锁，避免两个并发请求分别通过检查后共同移除最后管理员。

## 4. 核心数据模型

### 4.1 实体关系

```mermaid
erDiagram
    TENANT ||--o{ TENANT_MEMBERSHIP : contains
    USER ||--o{ TENANT_MEMBERSHIP : joins
    TENANT ||--o{ TICKET : owns
    TICKET ||--o{ TICKET_MESSAGE : has
    TICKET ||--o{ TICKET_EVENT : records
    TICKET ||--o{ AGENT_RUN : runs
    AGENT_RUN ||--o| ACTION_PLAN_SNAPSHOT : produces
    AGENT_RUN ||--o{ AGENT_CHECKPOINT : saves
    AGENT_RUN ||--o{ KNOWLEDGE_CITATION : cites
    KNOWLEDGE_BASE ||--o{ KNOWLEDGE_BASE_VERSION : versions
    KNOWLEDGE_BASE_VERSION }o--o{ DOCUMENT_VERSION : includes
    KNOWLEDGE_DOCUMENT ||--o{ DOCUMENT_VERSION : versions
    DOCUMENT_VERSION ||--o{ DOCUMENT_CHUNK : splits
    EMBEDDING_PROFILE ||--o{ EMBEDDING_INDEX_VERSION : defines
    KNOWLEDGE_BASE_VERSION ||--o| EMBEDDING_INDEX_VERSION : indexes
    TENANT ||--o{ CONNECTOR : owns
    CONNECTOR ||--o{ CONNECTOR_SNAPSHOT : snapshots
    CONNECTOR ||--o{ TOOL_DEFINITION : exposes
    TOOL_DEFINITION ||--o{ TOOL_VERSION : versions
    CONNECTOR_SNAPSHOT }o--o{ TOOL_VERSION : contains
    TOOL_DEFINITION ||--o{ TOOL_POLICY_VERSION : governed_by
    AGENT_RUN }o--|| TOOL_CATALOG_SNAPSHOT : binds
    AGENT_RUN }o--|| POLICY_SNAPSHOT : binds
    AGENT_RUN ||--o{ TOOL_EXECUTION : requests
    TOOL_VERSION ||--o{ TOOL_EXECUTION : executes
    TOOL_EXECUTION ||--o| APPROVAL : may_require
    TENANT ||--o{ AUDIT_EVENT : records
    TENANT ||--o{ IDEMPOTENCY_RECORD : deduplicates
```

`KNOWLEDGE_BASE_VERSION` 与 `DOCUMENT_VERSION`、`CONNECTOR_SNAPSHOT` 与 `TOOL_VERSION` 是多对多快照关系。关系行自身必须保存顺序、加入时间和内容哈希，确保版本集合可重建。

### 4.2 通用字段规范

除纯平台全局字典外，租户资源必须包含 `tenantId`。可变资源通常包含：

| 字段 | 说明 |
|---|---|
| `id` | 全局不透明 ID |
| `tenantId` | 授权和隔离边界；创建后不可变 |
| `version` | 乐观锁整数，每次语义变更递增 |
| `createdAt/createdBy` | 创建时间与已验证主体 |
| `updatedAt/updatedBy` | 最近变更时间与主体 |
| `deletedAt/deletedBy` | 可选逻辑删除标记；事实记录通常没有此字段 |
| `metadata` | 受 Schema、大小和键名白名单约束的扩展属性，不能存 Secret |

所有跨实体引用必须同时满足 `tenantId` 一致。禁止仅凭全局 ID 建立跨租户关系，即使 ID 理论上唯一；这是为了把误拼 ID 从数据泄露风险降为约束错误。

### 4.3 核心实体字段与约束

| 实体 | 关键字段 | 约束与不变量 |
|---|---|---|
| `Tenant` | `id/name/status/settingsVersion` | 当前部署只能存在一个 ACTIVE 租户；`status=ACTIVE/SUSPENDED/CLOSED` |
| `User` | `id/externalSubject/displayName/status` | `(tenantId,issuer,externalSubject)` 唯一；不把 IdP Token 持久化 |
| `TenantMembership` | `tenantId/userId/roleIds/status` | `(tenantId,userId)` 唯一；停用后立即失去新请求权限 |
| `Role` | `tenantId/name/permissionSet/status/version` | 名称租户内唯一；不能移除最后一个有效平台管理员角色绑定 |
| `GroupRoleMapping` | `tenantId/groupId/roleId/objectScope/status/version` | `(tenantId,groupId,roleId,objectScope)` 唯一；组成员以上游同步为准；权限读时计算并审计版本 |
| `TicketQueue/Team` | `tenantId/name/memberPolicy/status` | 队列/团队租户内唯一；停用前迁移开放工单 |
| `Ticket` | `number/title/description/status/priority/requesterId/queueId/teamId/assigneeId/category/externalReferences/version` | `(tenantId,number)` 唯一；团队队列与责任人同租户；状态只能通过状态机命令改变 |
| `TicketExternalReference` | `ticketId/type/valueHash/displayValue/sensitivity` | `(tenantId,type,valueHash,ticketId)` 唯一；搜索先按权限，敏感原值可加密 |
| `TicketMessage` | `ticketId/sequence/type/visibility/content/author/createdAt` | `(tenantId,ticketId,sequence)` 唯一；内容不可原地改写，纠错追加消息 |
| `TicketEvent` | `ticketId/sequence/eventType/fromStatus/toStatus/payload/actor/occurredAt` | 只追加；序列在工单内单调递增 |
| `Attachment` | `ticketId/storageObjectId/fileName/mediaType/size/contentHash/scanStatus` | 对象路径与父资源租户一致；扫描通过前不可下载或入模 |
| `UploadSession` | `targetType/provisionalTargetId/validationPolicyVersion/status/expectedHash/observedHash/observedMediaType/storageTempRef/expiresAt` | 只有 CONFIRMED 可转正式对象；按 targetType 校验；跨租户目标或哈希不符拒绝 |
| `AgentRun` | `ticketId/status/phase/trigger/snapshotIds/checkpointVersion/usage/failure` | 启动后 snapshot IDs 不可变；终态不回退 |
| `ActionPlanSnapshot` | `agentRunId/schemaVersion/content/contentHash/createdAt` | `(agentRunId, planVersion)` 唯一；审批引用内容哈希 |
| `AgentCheckpoint` | `agentRunId/sequence/phase/stateRef/stateHash/createdAt` | 只追加；恢复前验证快照和 Checkpoint 哈希 |
| `KnowledgeCitation` | `runId/chunkId/documentVersionId/pageRange/excerptHash` | 被引用版本不得在审计保留期内物理删除 |
| `KnowledgeBase` | `name/status/accessPolicy/activeVersionId/version` | `(tenantId,normalizedName)` 唯一；活动版本必须为 `ACTIVE` |
| `KnowledgeBaseVersion` | `kbId/versionNumber/status/documentSetHash/profileIds/indexVersionId` | `(tenantId,kbId,versionNumber)` 唯一；发布后不可变 |
| `KnowledgeDocument` | `kbId/name/currentVersionId/enabled` | 逻辑容器；同名可配置是否允许，但 ID 稳定 |
| `DocumentVersion` | `documentId/versionNumber/storageObjectId/contentHash/parserProfileId/status/qualityReviewStatus/indexCompatibilityStatus/pageCount` | `(documentId,versionNumber)` 唯一；同一知识库活动集合中内容哈希去重 |
| `ParsedArtifact/Page` | `documentVersionId/parserProfileVersion/adapterVersion/optionsHash/pageNumber/textRef/tableSummary/quality` | 复合缓存键包含当前物理租户和解析版本，禁止跨租户复用；页号在文档版本内唯一 |
| `DocumentChunk` | `documentVersionId/ordinal/content/contentHash/pageRange/headingPath/tokenCount` | `(documentVersionId,ordinal)` 唯一；Chunk 文本不可跨文档版本复用身份 |
| `EmbeddingProfile` | `provider/model/dimensions/metric/normalization/compatibilityKey/status` | 活动 Profile 名称在作用域内唯一；Secret 仅引用 |
| `EmbeddingIndexVersion` | `kbVersionId/profileId/dimensions/compatibilityKey/status/builtAt` | 每条向量维度和兼容键必须与索引版本一致 |
| `RetrievalQuery` | `snapshotId/queryHash/filters/resultRefs/latency/modelVersions` | 原始 query 可按敏感策略加密或缩短保留；结果引用不可伪造 |
| `Connector` | `name/type/baseUrl/authType/secretRef/status/version` | `(tenantId,normalizedName)` 唯一；地址和 Secret 变更触发重新测试；GRPC 在 MVP 强制 DRAFT |
| `ConnectorSnapshot` | `connectorId/sequence/definitionSetHash/status/reviewSummary/createdAt` | `DRAFT/VALIDATING/READY/ACTIVE/REJECTED/RETIRED`；发布后不可变；同步失败不替换活动快照 |
| `ToolCandidateReview` | `snapshotId/sourceToolRef/status/effectType/idempotencyCapability/evidenceRef/reviewer` | `PENDING/APPROVED/REJECTED`；所有候选有结论后快照才可发布 |
| `ToolDefinition` | `connectorId/sourceName/platformName/status/emergencyDisabledAt` | `(tenantId,platformName)` 唯一；同名跨 Connector 不冲突；紧急停用独立于历史快照实时生效 |
| `ToolVersion` | `toolId/versionNumber/schemas/definitionHash/sourceSnapshotId/effectType/idempotencyCapability/approvalContract/evidenceRef/reviewedBy` | `(toolId,definitionHash)` 唯一；审批契约变化必须产生新版本并使旧审批失效 |
| `ToolPolicyVersion` | `toolId/versionNumber/risk/minApprovalMode/roles/retry/resultRules` | 发布后不可变；只能加严第三方审批契约；`DENY` 优先级最高；MVP `CRITICAL` 只能 `DENY` |
| `ToolCatalogSnapshot` | `tenantId/contentHash/toolVersionRefs/createdAt` | 内容哈希唯一复用；Run 启动后不变 |
| `PolicySnapshot` | `tenantId/contentHash/policyVersionRefs/createdAt` | 保存实际判定使用的版本集合，而非仅指向“当前策略” |
| `Approval` | `executionId/provider/externalApprovalId/status/argumentHash/toolVersionId/policyVersionId/actorRef/ticketId/expiresAt/evidenceHash/lastQueriedAt` | 第三方审批只追加镜像；平台无本地 decision；一个执行最多一个当前审批尝试 |
| `ToolExecution` | `runId/toolVersionId/policyVersionId/actionScope/status/argumentHash/argumentsRef/resultRef/idempotencyKey/traceId` | `(tenantId,toolVersionId,actionScope,idempotencyKey)` 唯一；同键异参数哈希冲突；事实记录不可删除 |
| `IdempotencyRecord` | `scope/toolVersionId/actionScope/key/requestHash/status/responseRef/expiresAt` | `(tenantId,scope,toolVersionId,actionScope,key)` 唯一；请求哈希不同时冲突 |
| `AuditEvent` | `actor/action/object/result/time/trace/integrityHash` | 只追加；完整性链或签名覆盖关键字段 |
| `ConfigVersion` | `type/name/version/status/nonSecretConfig/secretRef` | 发布版本不可变；活动版本切换需审计 |
| `PromptVersion` | `name/version/schemaVersion/contentHash/status/activeAt/retiredAt` | 内容发布后不可变；Run 绑定具体 ID；旧 ACTIVE 原子回到 READY 才能成为回滚目标 |
| `PromptTest` | `promptVersionId/contentHash/evaluationPolicyVersion/status/metrics/failureSummary` | 测试结果只对完全相同内容哈希有效；不执行真实工具或保存模型私有思维链 |
| `ProfileTest` | `profileType/profileId/configVersion/status/capabilityResult/latency/errorSummary` | 测试事实独立保存；Secret 和完整 Provider 响应不进入结果 |
| `OutboxEvent` | `aggregateType/aggregateId/eventType/payloadRef/status/attempts` | 与业务变更原子产生；消费方按 event ID 幂等 |
| `Operation` | `type/objectType/objectId/status/phase/progressEvidence/resultRef/error/startedAt/completedAt` | 异步任务统一查询投影；不替代各领域 Run 权威事实 |
| `SearchQuery` | `actorId/types/queryHash/filters/resultRefs/expiresAt` | 短期保留；结果生成和读取都执行同一权限，敏感原文按策略不落盘 |
| `Notification` | `recipientId/type/objectRef/severity/readAt/emailDeliveryState/templateVersion/createdAt` | 站内通知与邮件送达分离；幂等事件不重复展示或发送 |
| `UserPreference` | `userId/tenantId/timezone/locale/notificationPolicy/version` | 不能覆盖组织安全/关键通知策略 |
| `Export` | `exportType/scope/fields/purpose/timezone/watermarkPolicy/status/objectRef/expiresAt` | READY 下载前再次授权；创建、下载和过期均审计 |

### 4.4 状态模型补充

本节是跨前端、API、事件和持久化使用的权威状态注册表；其他文档可提供用户可读映射，但不得另造后端枚举。

| 资源 | 状态集合 | 关键规则 |
|---|---|---|
| Ticket | `OPEN/TRIAGING/WAITING_INFO/PLAN_READY/WAITING_APPROVAL/EXECUTING/VERIFYING/RESOLVED/FAILED/ESCALATED/REJECTED/CLOSED` | 迁移遵循需求规格第 7 节；CLOSED 终态 |
| Agent Run | `QUEUED/RUNNING/WAITING_INFO/WAITING_APPROVAL/CANCELLING/SUCCEEDED/FAILED/REJECTED/CANCELLED` | 终态不回退；恢复创建新调度尝试而非改写事实 |
| Approval | `SUBMITTING/PENDING/APPROVED/REJECTED/EXPIRED/CANCELLED/UNKNOWN/STALE` | 第三方是事实源；Webhook 不放行；只有主动查询到绑定一致的 APPROVED 才可执行 |
| Tool Execution | `PENDING_POLICY/WAITING_APPROVAL/READY/EXECUTING/SUCCEEDED/FAILED/UNKNOWN/REJECTED/CANCELLED` | UNKNOWN 仅通过核对/人工裁决转 SUCCEEDED/FAILED；禁止普通重试 |
| Tool | `DISCOVERED/DRAFT/TESTING/READY/ACTIVE/DISABLED/RETIRED` | Tool 与 Connector Snapshot 状态独立；CRITICAL Tool 可 ACTIVE 供目录/审计，但生效 Policy 必须 DENY，永不可执行 |
| KnowledgeBase Version | `DRAFT/BUILDING/VALIDATING/READY/ACTIVE/FAILED/RETIRED` | 只有 READY 可原子切换 ACTIVE；历史引用保持原版本 |
| Prompt Version | `DRAFT/TESTING/READY/ACTIVE/RETIRED` | 发布后不可编辑；Run 绑定启动时 ACTIVE 版本 |
| Prompt Test | `QUEUED/RUNNING/SUCCEEDED/FAILED/CANCELLED` | 测试事实独立保存；仅匹配当前内容哈希且达标的结果可用于发布 |
| Connector | `DRAFT/READY/ACTIVE/DISABLED/RETIRED` | MCP/HTTP 测试成功后可 READY；激活要求活动快照；GRPC 在 MVP 始终 DRAFT；RETIRED 不可恢复 |
| Connector 健康 | `UNKNOWN/HEALTHY/DEGRADED/UNHEALTHY/DISABLED` | 健康状态不自动扩大或收回历史快照权限；新运行可按策略排除不健康 Connector |
| Connector Sync | `QUEUED/RUNNING/SUCCEEDED/FAILED/CANCELLED` | 只有成功且审核通过的结果可发布快照 |
| Connector Snapshot | `DRAFT/VALIDATING/READY/ACTIVE/REJECTED/RETIRED` | 只有 READY 可发布 ACTIVE；活动快照切换原子；紧急停用不依赖此状态 |
| Profile | `DRAFT/VALIDATING/READY/ACTIVE/DEGRADED/DISABLED/RETIRED` | 只有 DRAFT 可编辑；ACTIVE 故障为 DEGRADED，不回写历史运行 |
| Profile Test | `QUEUED/RUNNING/SUCCEEDED/FAILED/CANCELLED` | 独立于 Profile 生命周期；结果仅对发起时 configVersion 有效 |
| Processing Run | `QUEUED/SCANNING/PARSING/CHUNKING/EMBEDDING/INDEXING/VALIDATING/SUCCEEDED/FAILED/CANCELLED` | 每阶段可重试但必须保留尝试次数和错误分类 |
| Document Version | `RECEIVED/PROCESSING/READY/FAILED/DISABLED/RETIRED` | PROCESSING 的具体阶段看 Processing Run；READY 仍可能有独立 NEEDS_REVIEW 或 REBUILD_REQUIRED 标记；DISABLED 可显式 enable 回 READY |
| Document Quality Review | `NOT_REQUIRED/NEEDS_REVIEW/APPROVED/REJECTED` | 与处理流水线状态独立；低 OCR 置信时 NEEDS_REVIEW |
| Index Compatibility | `OK/REBUILD_REQUIRED` | 与文档处理状态独立；模型兼容键变化时提示重建 |
| Index Version | `BUILDING/VALIDATING/READY/ACTIVE/FAILED/RETIRED` | 同一知识库至多一个活动索引；切换必须原子；DRAFT 属于 KnowledgeBaseVersion 而非 Index Version |
| Upload Session | `CREATED/UPLOADING/UPLOADED/VERIFYING/CONFIRMED/REJECTED/EXPIRED/ABORTED` | 只有 CONFIRMED 可生成正式附件/文档版本 |
| Operation | `QUEUED/RUNNING/WAITING_INPUT/WAITING_APPROVAL/SUCCEEDED/FAILED/CANCELLED` | 统一任务中心投影；精确领域状态仍以对应 Run 为准 |
| Export | `QUEUED/RUNNING/READY/EXPIRED/FAILED/CANCELLED` | 到期后下载对象删除，但导出审计事实保留 |

## 5. 唯一约束与索引建议

以下是访问模式与数据完整性要求，不规定具体索引语法。

| 数据集 | 唯一约束 | 主要查询索引建议 |
|---|---|---|
| Ticket | `(tenantId, ticketNumber)` | `(tenantId,status,updatedAt desc,id)`；`(tenantId,assigneeId,status,updatedAt desc)`；受控全文索引覆盖 title/description |
| TicketMessage/Event | `(tenantId,ticketId,sequence)` | `(tenantId,ticketId,sequence)`；事件按 `eventType,occurredAt` 的审计检索索引 |
| AgentRun | - | `(tenantId,ticketId,createdAt desc,id)`；Worker 使用 `(status,nextAttemptAt,createdAt)`，并避免全表竞争 |
| KnowledgeBase | `(tenantId,normalizedName)` | `(tenantId,status,updatedAt desc)` |
| DocumentVersion | `(documentId,versionNumber)`；活动集合内 `(tenantId,kbId,contentHash)` | `(tenantId,kbId,status,updatedAt)`；`contentHash` 去重查询 |
| DocumentChunk | `(documentVersionId,ordinal)` | `(tenantId,kbVersionId,documentVersionId)`；元数据过滤列索引 |
| Embedding Vector | `(indexVersionId,chunkId)` | 每个兼容索引版本建立向量近邻索引；查询必须同时包含 tenant/kb/indexVersion 过滤 |
| Connector | `(tenantId,normalizedName)` | `(tenantId,status,healthStatus)` |
| ToolDefinition/Version | `(tenantId,platformName)`；`(toolId,definitionHash)` | `(tenantId,connectorId,status)`；定义搜索按名称/标签而非任意 Schema 全文 |
| ToolExecution | `(tenantId,toolVersionId,actionScope,idempotencyKey)`，并校验 `argumentHash` | `(tenantId,ticketId,createdAt desc)`；`(tenantId,runId,createdAt)`；`(status,nextAttemptAt)` |
| Approval | 当前第三方审批尝试对 execution 唯一；`externalApprovalId` 在 Connector 内唯一 | `(tenantId,status,expiresAt)`；`(tenantId,externalApprovalId)`；`(tenantId,ticketId,createdAt desc)` |
| AuditEvent | `id` 全局唯一 | `(tenantId,occurredAt desc,id)`；`(tenantId,objectType,objectId,occurredAt)`；`traceId` |
| IdempotencyRecord | `(tenantId,scope,toolVersionId,actionScope,key)`；非工具 API 的 toolVersionId/actionScope 使用约定空值 | `expiresAt` 清理索引 |
| OutboxEvent | `eventId` 唯一 | `(status,nextAttemptAt,createdAt)`；已发布数据采用分区或归档降低热索引体积 |

虽然每个生产租户拥有独立数据库和向量索引，`tenantId` 仍必须位于大多数租户查询索引前缀并参与约束，便于恢复校验和纵深防御。禁止为了节省资源把多个租户重新合并到共享向量索引，也不能在召回后过滤跨租户命中。

## 6. 数据生命周期与删除

保留期应可按租户策略、法规和 Legal Hold 覆盖。下表是 MVP 默认建议：

| 数据 | 默认保留 | 删除/归档规则 |
|---|---|---|
| 工单、消息、事件 | 工单关闭后 3 年 | 先归档；消息可按隐私请求脱敏，但状态事件和脱敏证明保留 |
| 工单附件 | 工单关闭后 180 天 | 若被 Agent Run、审批或审计引用，则保留哈希和必要证据，原文件按政策延长或脱敏删除 |
| Agent Run、计划、Checkpoint、引用 | 工单关闭后 3 年 | 不改写；大体积中间状态可转冷存储，保留校验哈希 |
| 工具执行与审批 | 完成后 3 年 | 输入输出仅保留脱敏摘要或加密对象；`UNKNOWN` 未裁决前不得清理 |
| 审计事件 | 至少 3 年，企业策略可更长 | 只追加、可 WORM 归档；不受普通资源删除 API 影响 |
| 原始知识文档 | 文档停用后 30 天宽限，再按租户策略 | 有历史引用或 Legal Hold 时延迟物理删除；引用保留版本与哈希 |
| Chunk 与向量 | 对应知识版本退役后 30 天回滚窗口 | 仅在无历史运行依赖且引用证据已固化后删除；旧索引分批清理 |
| 解析中间产物 | 处理完成后 7 天 | 失败诊断只保留安全摘要；OCR 临时文件尽快删除 |
| RetrievalQuery 原文 | 30 天 | 可只保留 query hash、过滤和命中引用；敏感租户可配置为不落原文 |
| IdempotencyRecord（API） | 至少 24 小时 | 到期清理；不能早于客户端安全重试窗口 |
| Connector 测试原始响应 | 最多 24 小时 | 默认只保留脱敏摘要和指标 |
| 审计导出文件 | 24 小时 | 到期物理删除；导出请求和下载事件长期审计 |
| Secret | 不进入业务数据库 | 仅保存 Secret Provider 引用；轮换不影响历史审计可读性 |

删除采用“两阶段”：先 `deletedAt`/停用并阻止新引用，再在宽限期、引用检查、Legal Hold 和审计确认通过后物理清理。知识库、Connector、工具和配置的历史快照即使业务资源删除，也至少保留足以解释历史运行的定义哈希、非敏感摘要和版本关系。

## 7. 版本、快照与重放规则

### 7.1 版本层级

- `version`：可变资源的乐观锁版本，不表示业务发布版本。
- `versionNumber`：知识库、文档、工具、策略、Prompt 等业务版本号；发布后不可变。
- `contentHash/definitionHash`：规范化内容的完整性与去重标识；哈希相同不意味着跨租户可共享授权。
- `snapshotId`：某次运行看到的版本集合。快照必须可根据成员关系和内容哈希验证，但不依赖“当前活动版本”。

### 7.2 Agent Run 冻结内容

Run 创建事务必须解析并保存：

1. Prompt Version；
2. Chat Model Profile 的非敏感版本标识；
3. 每个知识库的发布版本、Embedding Index Version 和检索配置；
4. 经主体、角色、租户和工单状态过滤后的 Tool Version 集合；
5. Tool Policy Version 集合；
6. ActionPlan Schema 版本与输出过滤规则。

恢复 Run 时使用这些冻结引用。若依赖被管理员紧急吊销，平台可以拒绝继续并记录 `POLICY_REVOKED`，但不能静默替换为新工具定义后继续。

### 7.3 重建与切换

Embedding Profile 变化时创建新的 Index Version，重算并验证后原子切换。构建期间旧活动索引继续服务；失败不会影响旧版本。知识库发布只允许指向 `READY` 且兼容键一致的索引。历史 Run 与 Citation 永远解析到原知识/文档/Chunk 版本。

### 7.4 审批一致性

第三方审批提交、查询镜像和执行校验共同绑定 `executionId + externalApprovalId + toolVersionId + policyVersionId + argumentHash + expectedEffectHash + actorRef + tenantId + ticketId`。任何一项变化都使审批 `STALE` 并创建新候选。这样做是为了保证第三方批准的主体、工具和参数与平台最终执行完全一致。

## 8. 租户隔离、安全与审计要求

### 8.1 隔离规则

1. 每个租户独立部署应用、数据库、对象存储、向量索引、队列和密钥；API 启动配置固定一个不可变部署租户 ID。
2. 身份中间件先建立不可变 `ActorContext`，包含 actor、部署 tenant、roles、permissions 和 request/trace IDs；OIDC 声明必须与部署租户一致，业务请求体中的同名字段不得覆盖它。
3. 所有数据访问仍自动注入 `tenantId`；按 ID 查询也必须带租户条件，以防迁移、恢复或错误导入破坏物理边界。
4. 复合关系约束保证父子实体 `tenantId` 一致；批量 API 在任一项租户不一致时整体拒绝，避免部分成功泄露存在性。
5. 对象存储使用租户独立桶/账户和密钥，数据库/pgvector/队列/Secret Provider 也使用租户专属资源；仅使用前缀隔离不满足生产要求。
6. 向量检索、全文搜索、缓存键、幂等作用域和限流键继续包含租户维度，且不得建立跨租户缓存或集中业务数据索引。
7. 平台默认配置由部署模板复制到租户环境，运行时不存在读取其他租户活动配置的全局数据面。
8. 日志和指标标签不得包含工单正文、文档内容、工具参数或高基数用户 PII；集中观测只汇聚最小非业务指标。

P1-02 固定以下部署配置名，后续 Adapter 只能读取当前进程注入的值，不得查询跨租户全局配置：

| 配置 | 契约 |
|---|---|
| `WORKORDER_TENANT_ID` | 当前物理部署唯一 UUID；后续身份、数据访问和审计必须与其一致 |
| `WORKORDER_TENANT_SLUG` | 仅用于部署资源命名，不作为业务授权依据 |
| `WORKORDER_DATABASE_URL/USERNAME/PASSWORD_FILE` | 当前租户数据库端点、账号和 Secret 文件引用 |
| `WORKORDER_QUEUE_REDIS_URI/NAMESPACE/REDIS_PASSWORD_FILE` | 当前租户队列端点、纵深命名空间和 Secret 文件引用 |
| `WORKORDER_OBJECT_STORAGE_ENDPOINT/BUCKET/ACCESS_KEY_FILE/SECRET_KEY_FILE` | 当前租户对象存储端点、独立桶和凭证引用 |

配置文件只保存 `_FILE` 引用，Secret 值由部署时挂载；缺失引用或解析失败时，后续对应 Adapter 必须快速失败，不得回退到共享资源或默认凭证。

### 8.2 敏感数据

- Secret、Token、Cookie、私钥和完整认证 Header 禁止进入 API 响应、模型上下文、审计 changes 和普通日志。
- 工具输入/输出、工单正文和文档内容属于可发送到部署启用外部模型的业务数据，但仍需按分类策略加密、最小化、脱敏与截断；认证材料检测和移除失败时必须阻断模型调用。审计保留字段级“存在/变更”信息即可。
- Connector 输出经过 outputSchema、字段 allowlist、最大字节数、内容类型和敏感模式过滤后才能交给 Agent。
- Prompt Injection 检测结果是辅助信号，不能替代确定性的工具白名单、权限和审批。

### 8.3 审计覆盖矩阵

| 动作 | 必审计信息 |
|---|---|
| 工单状态/分派/可见性变化 | 前后状态、原因、操作者、资源版本 |
| Agent Run 启动/恢复/取消/终止 | 触发者、绑定快照、Checkpoint、结果 |
| 知识上传/发布/重建/删除 | 内容哈希、版本、Profile、扫描与发布结果 |
| Connector 新增/地址或认证引用变更/测试/同步 | 非敏感前后差异、健康结果、工具集合哈希 |
| 工具策略变化 | 风险、第三方审批契约、平台加严策略、角色、重试和结果过滤规则的版本差异 |
| 工具执行 | 发起者、参数哈希、策略判定、审批、下游关联 ID、最终或未知状态 |
| 第三方审批提交/查询 | externalApprovalId、第三方状态、决定人/意见摘要、绑定哈希、查询时间、证据哈希和过期校验 |
| 配置与 Prompt 激活 | 旧/新版本、操作者、测试结果摘要 |
| 审计查询与导出 | 查询范围、申请者、结果数量、下载事件 |

审计写入失败时，高风险写操作、第三方审批提交/查询镜像、配置发布和权限变更必须失败关闭；普通只读请求可按可用性策略继续，但至少产生可监控的告警与补偿记录。

## 9. 契约演进与兼容性

- `/api/v1` 内允许新增可选响应字段、增加新列表过滤条件和新增错误码；客户端必须容忍这些变化。
- 删除/重命名字段、改变字段类型、收紧原有合法输入、改变状态语义或分页默认顺序属于破坏性变更，需要新 API 大版本或明确迁移窗口。
- 枚举新增对客户端可能是破坏性变化。所有客户端必须实现 UNKNOWN 回退；服务端对请求中的未知枚举仍拒绝。
- ActionPlan、工具 Schema、Prompt、审计 payload 和事件 payload 各自包含 `schemaVersion`。消费者按版本解析，不以部署版本猜测结构。
- 异步事件至少一次投递；消费者按 `eventId` 幂等。事件不得只包含可变资源的“当前值”，应带资源版本和必要事实摘要。
- OpenAPI 文档、字段级 Schema、权限矩阵和状态迁移测试应作为发布门禁；本规格与 OpenAPI 冲突时，应先修订并评审规格，不能靠实现行为形成隐式契约。

## 10. MVP 契约验收清单

- 当前物理租户部署内重复幂等键不会创建两个工单、Agent Run、第三方审批提交或工具写执行；参数不同返回冲突。
- 非法工单迁移返回 `INVALID_STATE_TRANSITION`，同时不改变工单和事件序列。
- Agent Run 可从响应追溯 Prompt、知识、工具和策略的具体快照。
- 文档内容只有在同租户/安全域且 contentHash、Parser Profile/Adapter 版本和有效选项均相同时才可复用解析结果；跨租户不返回缓存命中差异；Embedding 不兼容时拒绝混写。
- 检索在向量召回前完成租户、知识库和索引版本约束，并返回文档版本与页码引用。
- Connector 同步失败不替换活动目录；工具定义变化不影响运行中的 Agent Run。
- HIGH 或第三方契约/平台加严策略为 `REQUIRED` 的工具，没有主动查询获得绑定一致的第三方 `APPROVED` 时不能进入 `READY/EXECUTING`；CRITICAL 在 MVP 始终 DENY。
- 参数、工具版本、主体、租户或工单关键状态变化会使审批 `STALE`，并重新做 Schema、权限、风险、工具版本校验和第三方审批提交。
- 写执行超时进入 `UNKNOWN`，不会自动重放；核对操作和人工裁决完整审计。
- API、审计和 Agent 上下文均不出现明文 Secret；下载和导出链接短期有效。
- 所有跨资源引用均校验同一 `tenantId`；越权读取不泄露资源存在性。
- 历史 Citation、审批与执行可在活动知识库、工具策略或 Connector 变化后继续准确解析。
