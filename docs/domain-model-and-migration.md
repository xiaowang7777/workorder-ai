# 领域模型与数据库迁移实现说明

## 1. 目的与边界

本文记录 PRD 中领域模型到 Java 代码、PostgreSQL 表和 Flyway 迁移的对应关系。当前交付只实现不可变数据载体、权威状态枚举、关系约束、唯一约束和查询索引，不实现 Controller、应用服务、仓储、状态机命令、Worker、Adapter、审批轮询或补偿逻辑。

模型使用 Java 17 `record` 表达数据契约。记录不包含状态迁移方法，是为了防止在业务规则尚未实现时形成可绕过审计与授权的半成品入口。SQL 使用 `varchar + CHECK` 保存状态，而不使用 PostgreSQL enum；这样新增状态时可以通过普通版本迁移评审兼容性，不需要重建 enum 类型依赖。

## 2. 领域边界与代码位置

| 领域 | Java 模型 | 主要实体 |
|---|---|---|
| 身份与授权 | `modules/security/.../domain/IdentityModels.java` | Tenant、User、Membership、Role、GroupRoleMapping、UserPreference |
| 工单 | `modules/ticket/.../domain/TicketModels.java` | Queue、Team、Ticket、ExternalReference、Message、Event、Attachment、UploadSession |
| 知识与解析 | `modules/knowledge/.../domain/KnowledgeModels.java` | KnowledgeBase/Version、Document/Version、ParsedArtifact/Page、Chunk、ProcessingRun、IndexVersion、Vector |
| 模型 Profile | `modules/model/.../domain/ModelProfileModels.java` | ChatModelProfile、EmbeddingProfile、ParserProfile、ProfileTest |
| Agent | `modules/agent/.../domain/AgentModels.java` | AgentRun、KnowledgeSnapshot、ActionPlan、Checkpoint、Citation、RetrievalQuery、Tool/Policy Snapshot |
| Connector 与 Tool | `modules/connector/.../domain/ConnectorModels.java` | Connector、Sync、Snapshot、CandidateReview、ToolDefinition/Version、PolicyVersion |
| 审批与执行 | `modules/execution/.../domain/ExecutionModels.java` | Approval、ApprovalObservation、ToolExecution、IdempotencyRecord |
| 平台事实 | `modules/config/.../domain/PlatformModels.java` | Audit、Config/Prompt Version、PromptTest、Outbox、Operation、Search、Notification、Export |

跨领域只共享 `ActorRef`、`ObjectRef`、`PageRange` 和安全失败摘要。这样做是为了避免领域模块依赖第三方 SDK、应用入口或其他领域的完整对象图。

## 3. 迁移顺序

| 迁移 | 表与约束范围 | 依赖原因 |
|---|---|---|
| `V1__identity_and_tenant.sql` | 租户、用户、成员、角色、成员角色、组角色、偏好 | 所有租户资源和主体引用的根 |
| `V2__ticket_domain.sql` | 队列、团队、工单、引用、消息、事件、附件、上传会话 | Agent、执行和通知引用工单 |
| `V3__knowledge_and_model_domain.sql` | 模型 Profile、知识版本、文档、解析、Chunk、Processing、pgvector 索引 | Agent Run 冻结知识和模型版本 |
| `V4__agent_domain.sql` | Run、知识快照、计划、Checkpoint、引用、检索、工具/策略快照骨架 | Tool 成员外键需等待下一批 Tool Version |
| `V5__connector_and_execution_domain.sql` | Connector、同步、Tool、策略、执行、审批、幂等 | 补齐 V4 快照成员到发布版本的外键 |
| `V6__platform_facts.sql` | 配置、Prompt、审计、Outbox、Operation、搜索、通知、导出 | 补齐 Agent Run 到 Prompt Version 的外键 |

迁移只包含前向建表，不包含业务种子数据、默认知识文档或 Secret。生产租户数据库仍必须独立部署；`tenant_id` 同时存在于父子外键和唯一约束中，作为恢复、迁移和误导入场景的纵深防御。

## 4. 数据完整性基线

- 工单号、队列/团队名、知识库名、Connector 名和平台 Tool 名在租户内唯一。
- Message、TicketEvent、Checkpoint、版本快照成员使用父资源内单调序号和唯一约束。
- 知识版本—文档版本、Connector Snapshot—Tool Version、Run—知识版本、Tool/Policy Snapshot 成员均显式保存顺序与内容哈希，历史运行不读取“当前活动版本”。
- 文档解析缓存键包含租户、内容哈希、Parser Profile 版本、Adapter 版本和选项哈希。
- Embedding Vector 同时绑定租户、索引版本、Chunk、维度和兼容键；维度由 `vector_dims` 约束，ANN 索引留给后续索引构建逻辑按版本创建。
- Tool Execution 幂等键按租户、Tool Version、Action Scope 唯一；通用幂等记录使用 PostgreSQL 17 的 `NULLS NOT DISTINCT` 统一工具和非工具请求。
- 审批支持历史重提，但同一执行最多一个 `is_current=true` 尝试；每次主动查询另存 ApprovalObservation，避免覆盖第三方事实。
- AuditEvent、TicketEvent、Checkpoint、ApprovalObservation 和 OutboxEvent 不提供普通逻辑删除字段；具体写保护、WORM 归档和更新权限由后续持久化实现负责。

## 5. 尚未实现

下列内容属于对应 GitHub issue 的内部逻辑或运行验证，不因本次模型和迁移落地而视为完成：

- 工单合法状态迁移、并发命令和只追加写入保护；
- OIDC 登录、租户上下文固定、RBAC 计算和资源级授权；
- Repository/DAO/ORM 映射、事务、Outbox 原子写入和消费重试；
- 上传安全校验、解析、切块、Embedding、索引构建/切换与检索；
- Agent 编排、Checkpoint 恢复、Tool 策略、审批查询和 UNKNOWN 补偿；
- API Controller、OpenAPI、分页/错误响应代码和管理台；
- Flyway 在应用启动时的装配，以及真实 PostgreSQL 17 + pgvector 0.8.2 的 Testcontainers 迁移验证。

Docker 可用后应使用正式迁移机制从空库依次执行 V1–V6，再执行 Flyway `validate`；测试不得用 H2 或 SQLite 替代 PostgreSQL/pgvector。
