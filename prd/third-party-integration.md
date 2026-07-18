# 第三方平台接入规范

版本：1.1.0  
状态：MVP 接入基线  
日期：2026-07-18

## 1. 接入原则

- 新平台优先实现 MCP Streamable HTTP Server。
- 已有 REST/gRPC 服务通过平台 Adapter 接入，无需重写核心业务。
- 只暴露原子、边界清楚、可鉴权、可审计的业务能力。
- 查询与修改工具分离，例如 `order.get` 与 `order.cancel` 不合并。
- 外部平台必须自行再次鉴权，不能假设工具网关已经完成所有授权。
- 用户先通过企业 OIDC 完成认证；平台只把第三方返回且当前主体有权使用的工具与平台本地允许集合取交集后提供给 Agent。
- 第三方版本化契约是审批要求的权威来源，并必须提供审批提交与查询入口；平台可以加严审批或拒绝，不能降低第三方要求。

### 1.1 接入方式选择

| 第三方现状 | 推荐方式 | 适用场景 | 上线要求 |
|---|---|---|---|
| 新建且面向 Agent 的能力 | MCP Streamable HTTP | 动态发现、标准 Schema、工具列表变化 | 完整生命周期、认证、分页、版本和契约测试 |
| 已有稳定 REST API | HTTP Adapter | 企业订单、CRM、物流等遗留系统 | 固定 Base URL/method/path，OpenAPI/Schema 审核 |
| 已有内部 gRPC 服务 | gRPC Adapter | 低延迟、强类型内部服务 | 固定 Stub/方法映射、Metadata 身份、截止时间 |
| 长任务/批处理平台 | 任一 Adapter + Operation 模式 | 报表、批量变更、异步审批 | 提交、查询、取消、Webhook/轮询四类能力 |
| 只提供数据库或脚本 | 先建设受控业务服务 | 任何场景 | 不允许 Agent 直接连接数据库或执行脚本 |

无论采用哪种协议，平台内都转换为统一的 Connector、Tool Definition、Tool Policy、Tool Snapshot、Tool Execution 和标准错误。

## 2. MCP 接入

第三方平台至少实现：

- 健康检查；
- `tools/list`；
- `tools/call`；
- JSON Schema 输入；
- 推荐提供 outputSchema；
- 工具变化时发送 `notifications/tools/list_changed`。

工具命名推荐：

```text
domain.resource.action
order.order.get
order.refund.create
logistics.shipment.track
```

工具描述必须说明：适用条件、禁止场景、参数语义和副作用。不要把权限判断仅写在描述中，服务端必须执行真实鉴权。

### 2.1 MCP 会话与生命周期

1. 平台先发起 `initialize`，协商协议版本、客户端信息和能力。
2. 初始化成功后发送 initialized 通知；会话型服务返回的 Session ID 由 Connector Adapter 管理。
3. 平台按分页调用 `tools/list`，标准化并保存定义哈希。
4. 建立已认证 ActorContext 后，按第三方支持的主体能力/工具可见性接口或带委托声明的 `tools/list` 获取当前主体可调用集合，再与平台 RBAC/策略取交集并冻结 Tool Snapshot。
5. 调用时发送 Tool Snapshot 中的外部名称和已校验参数。
6. 收到 `notifications/tools/list_changed` 或 TTL 到期后只标记“待同步”，不在运行中的 Agent Run 内替换快照。
7. 会话过期、协议版本不兼容或服务重启时重新初始化，并记录连接事件。

平台同时接受 JSON 与 SSE 响应，但必须限制事件数量、单事件大小、总响应时长和重连次数。生产环境不得依赖旧式、未评审的传输模式作为唯一接入路径。

### 2.2 MCP Tool Definition 标准化

| 来源字段 | 平台字段 | 处理规则 |
|---|---|---|
| name | externalName | 保留原名；平台唯一名增加 Connector 前缀 |
| title/description | title/description | 截断、去除控制字符，并视为不可信内容 |
| inputSchema | inputSchema | 必须为受支持 JSON Schema 子集 |
| outputSchema | outputSchema | 推荐必填；缺失时执行更严格结果限制 |
| annotations | providerHints | readOnly/destructive/idempotent 等通用注解仅作建议；审批不得依赖非版本化普通注解 |
| 版本化 approval 扩展/外部契约 | approvalContract | 审批模式、提交入口、查询入口、绑定字段和状态映射是权威要求；缺失或校验失败时写操作默认拒绝 |
| icons/_meta | display/providerMeta | 字段 allowlist；不得进入模型执行参数 |

管理员发布工具时由平台审核第三方 `readOnly/destructive/idempotent` 等提示，但不得覆盖第三方已验证审批契约来降低要求。审批契约、通用注解或 Schema 变化都会产生新 Tool Version，并使旧审批绑定失效。

## 3. HTTP Adapter 契约

HTTP Connector 管理配置示例：

```json
{
  "name": "order-platform",
  "type": "HTTP",
  "baseUrl": "https://orders.internal.example",
  "authentication": {
    "type": "OAUTH2_CLIENT_CREDENTIALS",
    "secretRef": "ORDER_PLATFORM_CLIENT_SECRET"
  },
  "allowedHosts": ["orders.internal.example"],
  "tools": [
    {
      "name": "order.get",
      "method": "GET",
      "path": "/internal/orders/{order_id}",
      "approval": {"mode": "AUTO"},
      "inputSchema": {
        "type": "object",
        "properties": {"order_id": {"type": "string"}},
        "required": ["order_id"]
      }
    }
  ]
}
```

`baseUrl`、HTTP method 和 path template 只来自管理员配置；模型参数只能填充 Schema 允许的 path/query/body 字段。

### 3.1 HTTP 安全映射

- Base URL、代理、证书、method、path template、固定 Header 和认证方式属于 Connector 管理配置。
- Path 参数必须逐段编码，禁止出现 `..`、协议分隔符、主机替换或二次 URL。
- Query 与 Body 仅接受 Schema 中声明字段，未知字段默认拒绝。
- 重定向默认关闭；确需启用时目标仍必须通过 allowlist，且不得转发认证 Header 到不同主机。
- 响应只保留 outputSchema/字段 allowlist 中的数据，再执行脱敏和长度限制。
- OpenAPI 导入只生成 DRAFT 候选 Tool；不能自动发布全部接口。

## 4. gRPC Adapter 契约

MVP 只支持导入 Proto/Descriptor、生成候选 JSON Schema 和审核方法映射；Connector 保持 DRAFT，不进行网络测试、认证、发布或工具调用。以下运行时规则是 1.1 实际 Adapter 的预先契约，不能据此在 MVP 宣称已支持执行。

- Proto 文件或 Descriptor Set 由管理员导入。
- 平台生成候选工具后，管理员选择允许暴露的方法。
- 每个 RPC 映射为稳定工具名和 JSON Schema。
- Metadata 中传递平台签发的短期服务身份和 `traceparent`。
- 流式 RPC 在 MVP 中映射为异步 Operation，不直接将无限流返回模型。

### 4.1 gRPC 映射规则

| gRPC 概念 | 平台映射 |
|---|---|
| Package.Service/Method | 管理员审核后的稳定工具名 |
| Protobuf Request | JSON Schema 输入；oneof、enum、bytes 明确转换规则 |
| Protobuf Response | outputSchema；未知字段不进入模型 |
| Deadline | Tool Policy 超时上限内的 gRPC deadline |
| Status Code | 平台统一错误码和 retryable 属性 |
| Metadata | 服务身份、traceparent、execution ID；不接受模型自定义 |
| Server/Client Stream | 异步 Operation 或不支持，发布时明确 |

## 5. 通用执行上下文

工具网关维护以下上下文，但不要求业务参数包含这些字段：

```json
{
  "executionId": "uuid",
  "ticketId": "uuid",
  "tenantId": "default",
  "actorId": "user-1",
  "idempotencyKey": "uuid",
  "traceId": "trace-id",
  "deadline": "2026-07-18T12:00:00Z"
}
```

上下文优先通过受保护 Header、gRPC Metadata 或 MCP `_meta` 传递。第三方平台不能信任客户端传入的 `actorId/tenantId`，应以已验证令牌中的声明为准。

## 6. 返回值规范

成功：

```json
{
  "success": true,
  "data": {"order_id": "ORD-1", "status": "PAID"},
  "operationId": null,
  "warnings": []
}
```

业务失败：

```json
{
  "success": false,
  "error": {
    "code": "ORDER_NOT_REFUNDABLE",
    "message": "订单当前状态不允许退款",
    "retryable": false
  }
}
```

长任务：

```json
{
  "success": true,
  "operationId": "operation-123",
  "status": "ACCEPTED"
}
```

长任务必须同时提供查询 Operation 状态的只读工具或可信 webhook。

## 7. 幂等与重试

- 创建、修改、发送等工具必须接受幂等键。
- 相同幂等键和相同业务参数返回第一次执行结果。
- 相同幂等键但参数不同应返回冲突。
- 429、连接失败、服务暂时不可用可标记 retryable。
- 写操作超时默认状态为 UNKNOWN，除非第三方平台能证明请求未执行。

### 7.1 幂等键语义

- 幂等作用域至少包含租户、工具版本、业务动作作用域和幂等键；平台同时保存参数哈希，推荐由平台生成键并由第三方持久化。
- 第三方保存幂等键、请求参数哈希、最终状态和响应摘要，保留时间必须覆盖平台最大重试/补偿窗口。
- 同键同参数：返回首次结果；同键不同参数：返回 `IDEMPOTENCY_CONFLICT`；处理中：返回同一 operation ID。
- 查询型工具无需业务幂等，但仍需 `executionId` 用于追踪。

### 7.2 重试矩阵

| 场景 | 只读工具 | 已验证幂等写工具 | 非幂等/未验证写工具 |
|---|---|---|---|
| 连接前失败 | 可指数退避重试 | 可受限重试 | 仅在可证明未发送时重试 |
| 429/明确 Retry-After | 可重试 | 可按相同幂等键重试 | 不自动重试 |
| 5xx | 可重试 | 可按策略重试 | 不自动重试 |
| 读取超时/连接中断 | 可重试 | 先查询幂等结果/Operation | 置为 UNKNOWN，人工或补偿查询 |
| 4xx 业务/参数错误 | 不重试 | 不重试 | 不重试 |

## 8. 认证授权

优先级：

1. mTLS + OAuth2 Client Credentials/JWT assertion；
2. 企业服务网格身份；
3. 短期签名 Token；
4. 静态 API Key 仅限开发或受控遗留系统。

禁止：

- URL Query 传 Token；
- 在工具描述或参数 Schema 中写 Secret；
- 将工单用户的通用访问令牌原样透传给下游；
- 外部平台返回凭证、Cookie 或内部堆栈。

### 8.1 身份传递

推荐使用“两层身份”：平台 Connector 使用服务身份建立连接；平台签发短期、限 audience、限租户/动作的委托声明表达当前业务主体。第三方必须验证 issuer、audience、时效、租户和权限，不得信任普通 Header 中由客户端自报的 actor/tenant。

当第三方不支持委托身份时，应使用服务账号并在业务参数之外传递可审计的 actor reference；第三方仍需按服务账号权限和业务规则二次鉴权。

### 8.2 认证后的工具可见性

企业 OIDC 登录成功后，平台以当前 `ActorContext` 查询第三方可调用工具集合。MCP 可使用带最小委托声明的 `tools/list` 或版本化 capability 扩展；HTTP 平台必须在 Connector 契约中登记固定的只读 capability endpoint。响应只返回稳定工具名/版本和可选拒绝原因码，不返回 Secret、用户 Token 或任意可执行 URL。

平台最终目录是“第三方允许集合 ∩ 平台已发布 Tool Snapshot ∩ 平台 RBAC/工单状态/风险策略允许集合”。任一侧拒绝均不可见；查询失败时默认不向 Agent 暴露工具。Agent Run 启动后冻结交集，权限撤销影响新 Run，紧急停用仍实时覆盖已有 Snapshot。

## 9. 工具风险与发布治理

Tool 从发现到可用经历：`DISCOVERED → DRAFT → TESTING → ACTIVE → DISABLED → RETIRED`。

发布前管理员必须确认：

- 业务所有者、用途和禁止场景；
- 输入/输出 Schema 和敏感字段；
- 平台权威 `effectType=READ_ONLY/WRITE/DESTRUCTIVE`、`idempotencyCapability`、审核人和验证证据；第三方 read-only/destructive/idempotent annotation 仅作输入，不能直接发布；
- 风险级别、第三方版本化审批契约、平台加严策略、可用角色和工单状态；
- 超时、并发、重试、幂等、补偿和长任务机制；
- Connector/Tool 版本兼容性和回滚方案。

Tool Definition 或 Policy 的关键字段变化会创建新版本。Agent Run 使用启动时 Tool Snapshot，过期审批不能应用到新版本。

MVP 硬规则：`CRITICAL` 风险只能映射 `DENY`，不能通过例外理由、管理员权限或审批改为可执行；审批中心不生成可批准的 CRITICAL 请求。需要此类能力时转外部人工专用流程并在 1.1+ 重新评审。

### 9.1 第三方审批契约

需要审批的 Tool Version 必须提供不可变审批契约，至少包含：

- `mode=AUTO/REQUIRED/DENY`；
- 审批提交入口、只读查询入口和协议版本；
- 提交后返回的稳定 `approval_id`；
- 查询结果状态 `PENDING/APPROVED/REJECTED/EXPIRED/CANCELLED/UNKNOWN`；
- 结果中可核验的 `toolVersion/argumentHash/actorRef/tenantRef/requestedAt/expiresAt`；
- 认证、限流、超时、状态保留、幂等和错误语义。

平台流程固定为：创建候选执行并计算参数哈希 → 提交第三方审批 → 保存 `approval_id` 与提交证据 → 进入 `WAITING_APPROVAL` → 主动查询第三方状态 → 核验绑定字段与当前上下文 → 仅在 `APPROVED` 且完全匹配时进入 `READY`。平台不提供本地批准、修改后批准或拒绝接口；任何参数修改都创建新候选并重新提交。

第三方 Webhook 仅用于通知平台尽快刷新，不能直接把执行置为 `READY`。查询超时、未知状态、响应缺字段、签名/认证失败或绑定不一致一律失败关闭。平台保存脱敏响应摘要和证据哈希用于 3 年审计，不保存第三方 Token、Cookie 或完整敏感正文。

## 10. 错误标准化

| 平台错误码 | 含义 | 默认重试 | 工单/执行处理 |
|---|---|---:|---|
| CONNECTOR_UNAVAILABLE | 连接器不可用/熔断 | 视工具类型 | 保留计划，可人工处理 |
| CONNECTOR_AUTH_FAILED | 服务身份认证失败 | 否 | 连接器标记 DEGRADED 并告警 |
| TOOL_NOT_FOUND | 工具已删除或版本变化 | 否 | 当前 Snapshot 失效，重新规划 |
| TOOL_INPUT_INVALID | 参数不符合 Schema | 否 | 返回规划节点修正，不执行 |
| TOOL_FORBIDDEN | 第三方二次鉴权拒绝 | 否 | 记录安全/业务拒绝 |
| APPROVAL_REQUIRED | 第三方要求审批但尚未提交/通过 | 否 | 提交或继续查询审批，不调用业务工具 |
| APPROVAL_QUERY_FAILED | 审批查询不可用、未知或绑定不一致 | 否 | 保持阻断并告警，不把 Webhook 当作通过证据 |
| BUSINESS_REJECTED | 业务状态不允许 | 否 | 返回可解释业务原因 |
| RATE_LIMITED | 第三方限流 | 是 | 遵守 Retry-After 或排队 |
| TOOL_TIMEOUT_UNKNOWN | 写操作结果不确定 | 否 | 执行置 UNKNOWN，启动补偿 |
| OUTPUT_SCHEMA_INVALID | 返回不符合契约 | 视工具 | 隔离原响应，不返回模型 |
| IDEMPOTENCY_CONFLICT | 同键不同参数 | 否 | 阻断并告警 |

第三方原始错误保存在受限诊断区，前端和模型只接收平台标准错误、用户可理解说明和必要的业务字段。

## 11. Webhook 与长任务

- Webhook Endpoint 为平台固定地址，不允许 Agent 提供回调 URL。
- 第三方使用签名、时间戳和 nonce；平台校验重放窗口与事件唯一 ID。
- Webhook 先持久化再异步处理，返回成功不代表业务处理完成。
- 乱序事件通过 operation version/sequence 处理；重复事件幂等消费。
- Webhook 丢失时由 Operation 查询工具兜底；达到 SLA 后升级人工。
- 取消长任务是独立高风险 Tool，不能假设所有任务可取消或回滚。

## 12. Connector 健康与同步

| 检查 | 频率 | 失败处理 |
|---|---|---|
| 网络/TLS/DNS | 1–5 分钟 | 标记 DEGRADED，连续失败熔断 |
| 认证 | 启用/轮换/定期 | 凭证告警，不记录 Secret |
| 协议初始化 | 启用和会话重建 | 阻止工具同步 |
| 工具列表/契约哈希 | TTL 或变更通知 | 生成差异，待审核发布 |
| 只读合成探针 | 5–15 分钟 | 计入可用性，不修改业务数据 |
| 写工具演练 | 沙箱按发布门禁 | 禁止在生产健康检查中执行真实写入 |

同步结果需展示新增、删除、Schema 变化、描述变化、注解变化和策略影响。删除/变化不会立即影响运行中 Snapshot；管理员既可紧急停用整个 Connector，也可只停用单个 Tool。两种停用都必须在执行网关实时生效并覆盖已有快照和审批；单工具恢复需要根因复核、重新契约测试和新的激活动作，不能通过改回布尔开关静默恢复。

Connector 采用 `DRAFT/READY/ACTIVE/DISABLED/RETIRED` 生命周期。MCP/HTTP 通过连通性与协议测试后可进入 READY，存在审核发布的活动快照后才可 ACTIVE；DISABLED 恢复前必须重测。MVP 的 GRPC Connector 只允许 DRAFT 状态下导入 Proto/Descriptor 和静态映射校验，不提供网络测试、发布、激活或执行能力。

## 13. 第三方接入流程与职责

| 阶段 | 平台团队 | 第三方团队 | 业务/安全 |
|---|---|---|---|
| 申请 | 提供模板与网络要求 | 提交能力、Owner、SLA、数据分级 | 确认业务必要性 |
| 契约 | 标准化 Tool、审批镜像与错误 | 提供 Schema、幂等、鉴权、审批提交/查询契约 | 评估风险并确认平台加严规则 |
| 联调 | Connector、沙箱、契约测试 | 稳定测试环境和样例 | 提供验收数据 |
| 安全评审 | 出网、Secret、日志、限流 | 二次鉴权、审计、漏洞修复 | 批准上线 |
| 发布 | 冻结版本、灰度、监控 | 值班与回滚 | 业务验收 |
| 运营 | 监控、同步差异、事件响应 | SLA、变更通知 | 定期复核工具必要性 |

## 14. 接入验收

- 工具列表可同步且定义稳定。
- 输入、输出均通过 Schema 校验。
- 无权限调用返回明确错误。
- OIDC 登录后的主体只能看到第三方允许集合与平台 RBAC 允许集合的交集，重新认证或权限撤销后新 Run 使用新集合。
- `REQUIRED` 工具可提交审批并取得 `approval_id`；只有主动查询返回绑定一致的 `APPROVED` 才能执行，Webhook、缓存或本地按钮不能单独放行。
- 审批查询超时、`UNKNOWN`、拒绝、过期、参数/工具/主体变化均保持阻断并产生可审计原因。
- 幂等测试不产生重复副作用。
- 超时和重试行为符合工具声明。
- 日志能够通过 traceId 关联，但不包含 Secret。
- 工具列表变更不会破坏运行中的 Agent Run。
- MCP 初始化、会话过期、分页、SSE/JSON 响应和列表变化路径通过测试。
- HTTP 重定向、路径编码和 SSRF 测试通过；模型无法修改 Base URL/method。
- MVP 的 gRPC Descriptor 与方法映射通过静态契约校验且 Connector 保持 DRAFT；deadline、Metadata、状态码和长任务运行时验收属于 1.1。
- Webhook 签名、重放、乱序和重复事件测试通过。
- 实际接入时第三方 Owner、SLA、告警、变更通知和下线流程明确；首批系统未选定不影响基础工程，但阻断 Connector 阶段验收。

## 15. 下线与紧急停用

- 紧急停用在执行网关实时生效，优先于 Agent Run Snapshot 和已批准审批。
- 普通下线先阻止新 Snapshot 使用，再等待运行中任务结束，最后 RETIRE 工具。
- 删除 Connector 前确认无待审批、`PENDING_POLICY/WAITING_APPROVAL/READY/EXECUTING/UNKNOWN` 执行和活跃 Operation。
- 历史定义、策略、审批和执行事实按审计保留，不因下线删除。
- 替代工具上线时不得自动迁移参数；需显式映射、回归测试和重新审批风险。
