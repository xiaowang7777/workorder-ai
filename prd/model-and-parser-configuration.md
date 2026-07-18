# 模型、Embedding 与文档解析配置规格

版本：1.1.0  
状态：MVP 产品基线  
日期：2026-07-18  
适用后端：Java 17 / Spring Boot 3.5.x / Spring AI 1.1.x

## 1. 目标与边界

本规格定义平台如何配置、校验、启停和迁移 Chat Model、Embedding Model 与 PDF Parser。产品目标是让模型供应商、模型部署位置和文档解析方案可以替换，同时确保历史索引可追溯、不同向量空间不混写、密钥不暴露给前端或模型。

MVP 约束：

- Chat 与 Embedding 必须使用独立 Profile，二者不得共用“模型名即配置”的隐式逻辑。
- 每个知识库版本只能绑定一个 Embedding Profile 和一个固定向量维度。
- Parser 可按文档选择，但解析产物必须转换成平台统一的 `ParsedDocument` 结构。
- Provider 故障时不得悄悄切换到不同向量模型写入同一索引。
- Secret 只保存引用，不在数据库、配置查询接口、日志或浏览器中返回原值。
- MVP 正式支持 OpenAI、OpenAI-compatible、Azure OpenAI、Ollama 和 Local ONNX Profile；其他主流模型通过 Adapter 扩展。每个租户部署通过配置显式启用可用 Provider/模型，未启用或未通过契约测试的模型不出现在管理台。

## 2. 配置对象

### 2.1 Chat Model Profile

| 字段 | 必填 | 说明 | 校验 |
|---|---:|---|---|
| Profile ID | 是 | 平台内稳定标识 | 租户内唯一，发布后不可改 |
| 显示名称 | 是 | 管理台展示名称 | 2–80 字符 |
| Provider | 是 | OpenAI-compatible、Azure OpenAI、Ollama 等 | 从受支持枚举选择 |
| Base URL | 视 Provider | 模型 API 地址 | HTTPS；开发态本机地址可例外 |
| Model | 是 | 模型部署名或模型名 | 健康检查时验证 |
| Secret Ref | 远程模型必填 | Secret Manager/环境变量中的 key | 只允许合法引用名 |
| Temperature | 是 | 规划与总结随机性 | 0–2；规划默认 0.1 |
| Max Output Tokens | 是 | 单次最大输出 | 256–32768 |
| Connect/Read Timeout | 是 | 连接与响应超时 | 1–300 秒 |
| Max Retries | 是 | 仅对无副作用模型请求重试 | 0–3 |
| Enabled | 是 | 是否允许新 Agent Run 使用 | 默认关闭，测试通过后启用 |

### 2.2 Embedding Profile

| 字段 | 必填 | 说明 | 关键规则 |
|---|---:|---|---|
| Profile ID | 是 | 索引绑定的稳定标识 | 发布后不可修改 |
| Provider | 是 | 供应商或本地运行方式 | 见 Provider 矩阵 |
| Model | 是 | 模型名/部署名/本地包名 | 必须能健康检查 |
| Base URL | 视 Provider | 远程端点 | 必须通过出网 allowlist |
| Dimensions | 是 | 期望向量维度 | 首次测试结果必须完全一致 |
| Batch Size | 是 | 单批文本条数 | 1–256，按 Provider 限制收敛 |
| Max Input Tokens | 是 | 单条最大输入 | 超限在切块阶段处理，不静默截断 |
| Normalize | 是 | 是否做 L2 归一化 | 与距离度量一致，发布后不可变 |
| Distance Metric | 是 | cosine / inner product / L2 | 知识索引版本级固定 |
| Secret Ref | 远程模型必填 | 凭证引用 | 不可回显 |
| Timeout / Retry | 是 | 调用策略 | 429/5xx 可退避重试；4xx 不重试 |
| Enabled | 是 | 是否允许建新索引 | 已停用 Profile 仍可读历史元数据 |

### 2.3 Parser Profile

| 字段 | 必填 | 说明 |
|---|---:|---|
| Profile ID | 是 | 稳定标识 |
| Parser Type | 是 | MVP：TIKA、DOCLING_HTTP（可在 Profile 内启用 OCR）；独立 OCR_SERVICE Adapter 属于 1.1 |
| Max File Size | 是 | 最大 100 MB；可按部署配置更小值，不得放大硬上限 |
| Max Pages | 是 | 最大 10,000 页；可按部署配置更小值，不得放大硬上限 |
| Timeout | 是 | 单文档解析时限 |
| OCR Enabled | 是 | 是否允许 OCR |
| OCR Languages | OCR 时必填 | 如 `zh-CN,en` |
| Preserve Tables | 是 | 是否保留表格结构 |
| Preserve Page Number | 是 | 必须开启以支持引用定位 |
| Service URL | 外部解析器必填 | 固定受信地址，不接受用户覆盖 |
| Secret Ref | 视服务 | 外部解析服务凭证引用 |

## 3. Embedding Provider 支持矩阵

| Provider | MVP 级别 | 接入协议 | 典型模型 | 部署位置 | 说明 |
|---|---|---|---|---|---|
| OpenAI | 正式支持 | OpenAI Embeddings API | text-embedding-3-small/large | 公有云 | 支持 dimensions 参数时需与索引一致 |
| OpenAI-compatible | 正式支持 | OpenAI 兼容协议 | vLLM、LocalAI、Xinference 等暴露的模型 | 私有云/本地 | 上线前做兼容性与返回维度测试 |
| Azure OpenAI | 正式支持 | Azure OpenAI API | 企业部署的 Embedding deployment | 公有云/专有网络 | Endpoint、Deployment、API Version 独立配置 |
| Ollama | 正式支持 | Ollama Embeddings API | nomic-embed-text、mxbai-embed-large | 本地/私有云 | 适合开发和数据不出域场景 |
| Local ONNX | 正式支持 | 进程内 Transformers | all-MiniLM、BGE ONNX 包 | 应用节点 | 模型文件和 tokenizer 必须版本锁定 |
| Cohere | 扩展支持 | 原生 REST Adapter | embed-multilingual 系列 | 公有云 | 要记录 input type 与模型版本 |
| Voyage AI | 扩展支持 | 原生 REST Adapter | voyage 系列 | 公有云 | 适合检索质量优先场景 |
| Jina AI | 扩展支持 | 原生/OpenAI-compatible | jina-embeddings 系列 | 公有云/私有部署 | 上线前确认协议模式 |
| DashScope/Qwen | 扩展支持 | 原生 REST Adapter | text-embedding-v* | 公有云 | 适合国内网络与中文场景 |

“正式支持”表示纳入 MVP 管理台、健康检查、维度校验、批处理和验收用例；“扩展支持”表示架构和字段已预留，项目实施时按客户选型启用对应 Adapter。实际可用列表来自当前租户部署配置，不得仅因接口格式相似就宣称兼容，必须通过契约测试。

## 4. 本地 Embedding 模型要求

### 4.1 ONNX 进程内模式

- 模型文件、Tokenizer、词表和配置文件作为一个不可变 Model Package 管理。
- Model Package 以 SHA-256 标识，应用启动或首次加载时校验。
- 每个模型声明维度、最大 Token、池化方式、是否归一化、许可证和来源。
- 模型下载不在在线请求中发生；生产镜像或挂载卷应提前准备模型。
- JVM 内按 Profile 单例加载，限制并发和堆外内存，避免每次请求重复初始化。
- 启用 GPU 时必须记录运行时、驱动和设备要求；CPU 必须有可接受的降级容量。

### 4.2 Ollama 服务模式

- Ollama 被视为受控内部服务，不等同于进程内模型。
- 生产地址必须位于 allowlist，建议 mTLS 或服务网格身份。
- `/api/tags` 或等效能力用于确认模型存在；健康检查还必须执行样例 Embedding。
- 禁止在请求中由用户或 Agent 动态指定 Base URL 与任意模型名。

## 5. Profile 生命周期

| 状态 | 含义 | 允许动作 |
|---|---|---|
| DRAFT | 尚未验证 | 编辑、测试、删除 |
| VALIDATING | 正在健康检查 | 查看进度、取消 |
| READY | 测试通过但未启用 | 启用、再测试、复制 |
| ACTIVE | 可用于新运行或新索引 | 停用、复制、发起迁移；不可改关键字段 |
| DEGRADED | 健康检查连续失败 | 查看诊断、停用；已运行任务按策略失败或等待 |
| DISABLED | 禁止新使用 | 查看历史、重新验证 |
| RETIRED | 已完成迁移 | 只读保留，按保留策略清理 |

关键字段包括 Provider、Model、Dimensions、Normalize、Distance Metric 和本地模型哈希。关键字段发生变化时必须创建新 Profile 版本，不允许原地修改。

## 6. 健康检查与发布门禁

Embedding Profile 发布前必须完成：

1. DNS/TLS/代理和凭证检查。
2. 使用固定中文、英文和空白边界样例执行向量请求。
3. 验证返回为有限数值、维度与配置一致且不全为零。
4. 记录 P50/P95 延迟、最大批次、限流响应和费用估算。
5. 对本地模型记录 Model Package 哈希和运行节点能力。
6. 运行 20–50 条 Profile 冒烟集并记录 `evaluationPolicyVersion`；正式激活仍须在《部署、运维、测试与验收产品规格》第 17 节至少 100 条版本化金标集上达到 Recall@5、nDCG、引用和工具门禁，且相对生产基线不降超过 3 个百分点。
7. 只有 `READY` Profile 可被管理员启用。

健康检查不得把 Secret、完整请求正文或 Embedding 数组写入普通日志。

## 7. 索引绑定与模型切换

知识库逻辑版本与向量索引版本分离：

```mermaid
stateDiagram-v2
    [*] --> BUILDING: 已发布知识库草稿绑定 Profile 后创建索引
    BUILDING --> VALIDATING: 全量向量完成
    BUILDING --> FAILED: 解析/Embedding 失败
    VALIDATING --> ACTIVE: 质量门禁通过并原子切换
    VALIDATING --> FAILED: 质量不达标
    ACTIVE --> RETIRED: 回滚窗口结束
    FAILED --> BUILDING: 修复后重建
```

切换步骤：

1. 复制当前文档清单并创建新索引版本。
2. 复用内容哈希对应的解析产物；只有 Parser Profile 变化时才重新解析。
3. 用新 Embedding Profile 全量生成向量，不影响线上 active index。
4. 比较维度、数量、失败率、固定评测集 Recall@K/MRR 与人工抽检。
5. 通过后原子切换 `active_index_version`；在回滚窗口内保留旧索引。
6. 历史 Agent Run 始终显示当时的知识库版本、索引版本和模型 Profile。

禁止行为：将新旧模型向量混存在同一索引版本、维度不符时自动补零/截断、Provider 故障时无记录地降级为其他模型。

## 8. 文档解析路由

| 文档特征 | 默认解析器 | 升级条件 |
|---|---|---|
| 文本型 PDF、排版简单 | TIKA | 提取文本过少、表格结构丢失 |
| 多栏、复杂表格、图文混排 | DOCLING_HTTP | 超时或服务不可用时人工选择 Tika 降级 |
| 扫描件、图片型 PDF | MVP 使用 DOCLING_HTTP Profile 内置 OCR；1.1 可增加独立 OCR_SERVICE | OCR 置信度低则进入人工复核 |
| 加密、损坏、超大 PDF | 不自动处理 | 提示解密/拆分/重新上传 |

自动升级只允许从配置好的候选 Parser Profile 中选择。解析器失败时保存失败阶段、错误码和可重试属性，不把内部堆栈返回用户。

统一解析产物至少包含：文档 ID、内容哈希、页级文本、标题层级、表格、图片引用、页码、语言、解析器 Profile、解析器版本、警告和质量分。

## 9. 切块与检索相关配置

| 配置 | 建议默认值 | 说明 |
|---|---:|---|
| Chunk Token Size | 600 | 以 Token 为基准，避免按字符导致中英文偏差 |
| Overlap Tokens | 80 | 保留跨段语义；不得大于 Chunk 的 25% |
| Minimum Chunk Tokens | 40 | 过短内容与相邻段合并 |
| Heading Boundary | 开启 | 优先在标题和段落边界切分 |
| Table Handling | 独立 Chunk | 保留表头与页码 |
| Retrieval Top K | 8 | 初召回数量 |
| Rerank Top N | 4 | 进入 Agent 上下文的证据数 |
| Score Threshold | 按模型评测确定 | 不使用跨模型统一阈值 |

Embedding Profile 变化时，检索阈值和评测基线应随索引版本记录，不能沿用旧模型阈值。

## 10. 管理台配置体验

### 10.1 模型 Profile 列表

显示名称、类型、Provider、模型、维度、状态、绑定知识库数、最近健康检查、P95 延迟和负责人。Secret 只显示“已配置/未配置”，不显示掩码值以避免泄漏长度信息。

### 10.2 新建向导

步骤为“选择 Provider → 基础配置 → Secret 引用 → 行为参数 → 连接测试 → 样例向量/维度验证 → 保存草稿/启用”。失败时定位到具体步骤，已输入的非敏感字段保留。

### 10.3 模型切换向导

必须展示受影响知识库、预计文档/Chunk 数、预计时间与费用、额外存储、回滚窗口和评测差异。管理员二次确认后才创建重建任务，不能直接覆盖 active index。

### 10.4 Parser Profile 页面

支持上传一份不入库的测试 PDF，展示页数、文本长度、标题、表格、OCR 页、警告和耗时；测试文件按短期保留策略自动删除。

## 11. 错误码与用户提示

| 错误码 | 场景 | 用户提示 | 系统动作 |
|---|---|---|---|
| MODEL_PROFILE_DISABLED | Profile 未启用 | 选择已启用模型或联系管理员 | 不发起请求 |
| MODEL_AUTH_FAILED | Secret 无效 | 模型认证失败，请管理员检查凭证 | 标记 DEGRADED，不记录凭证 |
| MODEL_RATE_LIMITED | Provider 限流 | 模型服务繁忙，任务将稍后重试 | 指数退避，进入队列 |
| EMBEDDING_DIMENSION_MISMATCH | 返回维度不符 | 模型维度与索引配置不一致 | 阻断写入并告警 |
| EMBEDDING_NON_FINITE | 向量含 NaN/Infinity | 模型返回异常 | 阻断该批并隔离样本 |
| LOCAL_MODEL_NOT_FOUND | 本地包缺失 | 本地模型未部署到当前节点 | 停止调度该节点 |
| PARSER_UNSUPPORTED_FILE | PDF 不合法或不支持 | 请上传有效 PDF | 不入解析队列 |
| PARSER_TIMEOUT | 解析超时 | 文档解析超时，可重试或切换解析器 | 保留失败诊断 |
| OCR_LOW_CONFIDENCE | OCR 质量低 | 文档需要人工复核 | `qualityReviewStatus=NEEDS_REVIEW`，不混入处理流水线 status |
| INDEX_REBUILD_REQUIRED | Profile 关键字段变化 | 需创建新索引版本并重建 | 禁止原地修改 |

## 12. 安全与合规

OCR Profile 必须保存 Provider 原始置信度字段、平台归一化规则版本和可配置复核阈值；不同 Provider 分数不可直接横向比较。默认阈值需由代表性文档评测确定，修改阈值创建新的 Parser Profile 版本并只影响新任务。

- 远程模型的出网域名、解析服务地址和代理必须由管理员 allowlist 控制。
- 业务数据可发送到当前租户部署显式启用且完成合规评审的外部 Provider；数据分类用于选择最小上下文、脱敏和审计强度，不再默认把某一业务等级限制为仅本地模型。
- 发送外部模型前必须确定性移除 Secret、Token、Cookie、私钥、支付凭证、认证 Header 等认证数据；检测到无法安全移除时阻断调用。
- 记录 Provider、模型、Profile 版本、Token/字符量和调用结果，不记录完整原文或向量。
- 本地模型包需进行来源、许可证、漏洞和哈希审查。
- 删除 Secret 只影响后续调用；审计记录保留 Secret 引用 ID，不保留值。

## 13. 验收标准

1. 管理员可创建并测试 OpenAI、OpenAI-compatible、Azure OpenAI、Ollama 和本地 ONNX Profile。
2. 远程 Profile 缺少 Secret、Base URL 不受信或样例维度不一致时不能启用。
3. 知识库可显式选择 Embedding Profile，已发布索引不能原地改变维度。
4. 模型切换创建新索引版本，线上检索在完成前继续使用旧版本。
5. 最大 100 MB/10,000 页以内的普通 PDF 可由 Tika 解析；复杂/扫描 PDF 可按策略使用 Docling/OCR，超限在接收阶段拒绝。
6. 解析与 Embedding 的失败阶段、错误码、重试状态和关联文档在管理台可见。
7. 前端、API 响应、日志和审计中均不出现 Secret 原值。
8. 历史 Agent Run 可追溯到确切的模型、解析器、文档和索引版本。
