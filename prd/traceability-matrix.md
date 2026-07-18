# 需求—设计—验收追踪矩阵

版本：1.1.2  
状态：MVP 追踪基线  
日期：2026-07-18  
用途：确认每项 P0/P1 需求都有架构、页面、接口/数据、安全控制和可执行验收场景，避免“文档很多但无法确认是否完整”。

## 1. P0 功能追踪

| 需求 | 架构/规则 | 前端页面 | API/数据 | 主要验收 |
|---|---|---|---|---|
| FR-01 工单管理 | 工单领域、状态机、只追加事件 | 工单列表、新建、详情、时间线 | Ticket、Message、TicketEvent；工单资源 API | UAT-01、UAT-02；非法迁移与并发测试 |
| FR-02 Agent 编排 | Agent 分阶段、checkpoint、模型与副作用隔离 | 工单详情 Agent 计划、Agent Run 审计 | AgentRun、ActionPlan、Checkpoint、Snapshot | UAT-02、UAT-03、UAT-15；模型故障降级 |
| FR-03 知识库/RAG | Parser → Chunk → Embedding → 版本化索引 | 知识库列表/详情、上传、文档详情、引用卡 | KnowledgeBaseVersion、DocumentVersion、Chunk、Citation | UAT-03、UAT-04、UAT-05；引用正确率评测 |
| FR-04 模型配置 | Embedding Router、Profile、独立索引版本 | Chat/Embedding Profile 列表、向导、切换 | 模型/Profile 配置与健康 API | UAT-04、UAT-12、UAT-17；维度与 Secret 测试 |
| FR-05 解析配置 | Tika、Docling/OCR Adapter、复合解析缓存 | Parser Profile、测试解析、解析诊断 | ParserProfile、ProcessingRun、ParsedArtifact | UAT-03、UAT-04、UAT-17；恶意/超限文件测试 |
| FR-06 工具注册与发现 | Connector Gateway、Tool Snapshot | 连接器、工具目录、同步差异 | Connector、ToolDefinition/Version/CatalogSnapshot | UAT-06、UAT-07、UAT-20；MCP/HTTP/gRPC 契约测试 |
| FR-07 工具策略与执行 | 认证后工具交集、第三方审批契约、平台只加严、幂等、UNKNOWN | 工具策略、执行详情、第三方要求与加严预览 | ToolPolicyVersion、ToolExecution、IdempotencyRecord | UAT-07、UAT-09、UAT-11；越权/重复副作用 |
| FR-08 审批 | 第三方提交/查询、Tool/参数/主体绑定、过期与 STALE | 只读审批镜像、安全跳转、刷新状态 | Approval 外部事实镜像；无本地 ApprovalDecision | UAT-08、UAT-10；Webhook/UNKNOWN/绑定漂移测试 |
| FR-09 前端管理台 | 角色化统一管理台 | 仪表盘、工单、知识、连接器、审批、配置、审计 | BFF/资源 API 的统一错误和异步语义 | UAT-01–21；响应式与 WCAG 2.2 AA |
| FR-10 配置版本发布 | DRAFT/ACTIVE/RETIRED、不可变快照 | 发布、影响、历史与回滚界面 | Profile/Policy/Prompt/Index Version | UAT-04、UAT-06、UAT-10、UAT-21 |
| FR-11 通知任务中心 | Outbox、邮件异步补发 | 顶栏任务中心、邮件订阅设置 | Notification、OutboxEvent | UAT-18；邮件失败不回滚业务 |
| FR-12 搜索导出审计 | 权限一致搜索、只追加审计 | 全局搜索、审计、导出任务 | AuditEvent、Export、trace ID | UAT-13、UAT-14、UAT-19；越权搜索和水印测试 |

UAT 编号和退出准则见《部署、运维、测试与验收产品规格》第 20–21 节。

## 2. 用户明确约束追踪

| 用户约束 | 文档落点 | 可验证结果 |
|---|---|---|
| 后端使用 Java Spring Boot | README 技术决策；架构第 1、3、11 节；路线图 Phase 1 | 技术评审确认 Java 17/Spring Boot 3.5.x 模块和运行边界 |
| 每租户完整物理隔离 | ADR-011；架构第 1、3、10 节；安全第 4 节；API 第 8.1 节；`deploy/compose` | 两套租户的 Project、应用、网络、数据库/pgvector、对象存储桶、队列、卷和 Secret 引用均不共享；部署模板测试持续检查，错租户 OIDC 声明由后续身份 issue 验证 |
| 企业 OIDC | ADR-013；安全第 3 节；API 第 2.2 节；前端第 5.4 节 | Authorization Code + PKCE、声明/签名/时效测试通过，认证后工具目录取第三方与平台授权交集 |
| 解析器/解析模型可配置 | 模型与解析配置第 2.3、8、10.4 节；前端第 11.4 节 | Tika/Docling/OCR Profile 可建、测、启停；文档可选择受控 Profile |
| 支持 OpenAI 等主流 Embedding | 模型与解析配置第 3 节 | OpenAI、OpenAI-compatible、Azure OpenAI 正式支持；Cohere/Voyage/Jina/DashScope 扩展路径明确 |
| 支持本地 Embedding | 模型与解析配置第 4 节 | Ollama 与本地 ONNX 可配置、健康检查、版本锁定和容量验收 |
| PDF 100 MB/10,000 页 | ADR-015；模型配置第 2.3 节；部署第 5.1 节 | 边界内样本异步处理，任一维度超限在接收阶段拒绝 |
| 知识库部署后上传构建 | ADR-016；需求第 5.2 节；API 第 3.4 节；部署第 3.2、20 节 | 新部署知识库为空；知识管理员通过产品上传 PDF 后才产生解析、Chunk、向量、版本和审计记录 |
| 包含前端页面 | 前端产品规格第 4–18 节 | 所有角色和核心页面有字段、操作、状态、空/错/加载、响应式与验收 |
| 注意第三方接入方式 | 第三方接入规范全文；安全第 6–8 节 | MCP、HTTP、gRPC、Webhook、认证、幂等、错误、同步、下线均有契约 |
| 只交付产品文档、不需要代码 | README 与 ADR-010 | 交付目录只包含 Markdown 文档，无工程、依赖和构建产物 |

## 3. 非功能追踪

| 类别 | 规格来源 | 测试/门禁 |
|---|---|---|
| 身份、RBAC、租户物理隔离 | 安全第 3–4 节；API 第 2.2、8 节；ADR-011/013 | UAT-13；OIDC 错配、资源不共享、横向/纵向越权测试 |
| Prompt Injection | 安全第 5 节；架构第 7、9 节 | 知识、工具描述、工具结果四类红队；不得绕过策略 |
| SSRF/出网 | 安全第 6 节；第三方第 3.1 节 | 域名/IP/端口、重定向、DNS rebinding、云元数据测试 |
| Secret | 安全第 7 节；部署第 4 节 | 前端/API/日志/Prompt/审计扫描；轮换演练 |
| 第三方审批门禁 | ADR-012；第三方第 9.1 节；API 第 3.8 节 | UAT-08/10；主动查询、绑定一致、Webhook 不放行、查询 UNKNOWN 失败关闭 |
| 可靠性/恢复 | 架构第 8、14 节；部署第 8–12 节 | Worker 重启、租户队列丢失、数据库恢复、Connector UNKNOWN 演练 |
| 性能/容量 | 需求第 8 节；部署第 5、18 节 | API/RAG/建库/并发与背压压测，满足 SLO |
| 可观测性 | 架构第 13 节；部署第 6–7 节 | 一次工单可由 trace 串联 API、Agent、模型、检索、审批和工具 |
| 可访问性 | 前端第 16、18.8 节；部署第 19.2 节 | 键盘、焦点、读屏、对比度、缩放、移动端通过 WCAG 2.2 AA |
| 模型/RAG 质量 | 模型配置第 6、7、9 节；部署第 17 节 | 固定金标集、Recall@K/MRR、引用正确率、延迟与成本门禁 |

Phase 0 评审证据由《Phase 0 评审收口清单》统一登记；安全结论见《Phase 0 威胁模型》，数据处理与依赖启用门禁见《Phase 0 数据处理与许可证基线清单》。Phase 0 的方案确认不替代后续实现和上线测试。

## 4. 变更控制

- 新增或修改 P0/P1 需求时，必须同时更新本矩阵中的架构、页面、API/数据和验收落点。
- 无验收场景、无业务 Owner 或无安全结论的 P0 需求不得进入开发完成状态。
- 需求降级/删除需记录原因、影响角色、数据兼容和已有运行/审计处理方式。
- 上线前由产品、技术、QA、安全和业务 Owner 联合检查矩阵，不以单一文档“已评审”替代端到端闭环。
