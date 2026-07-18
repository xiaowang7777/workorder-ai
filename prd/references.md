# 标准、技术基线与参考资料

版本：1.0.0  
核对日期：2026-07-18

本文件记录产品文档使用的外部标准和技术基线。实施开始时应重新核对稳定版本、许可证、安全公告和供应商 API；产品规格中的 Adapter/Port 边界允许在不改变业务契约的情况下升级具体依赖。

## Java 与 Spring

- [Spring Boot 项目与版本](https://spring.io/projects/spring-boot)：后端技术基线和官方支持信息。
- [Spring Boot 3.5 系统要求](https://docs.spring.io/spring-boot/3.5/system-requirements.html)：Java、构建工具和容器要求。
- [Spring AI Reference](https://docs.spring.io/spring-ai/reference/)：模型 API、向量库、RAG、文档读取和可观测性总入口。
- [Spring AI Embeddings](https://docs.spring.io/spring-ai/reference/api/embeddings.html)：Embedding Model 抽象及 Provider 使用方式。
- [Spring AI ONNX Transformers Embeddings](https://docs.spring.io/spring-ai/reference/api/embeddings/onnx.html)：进程内本地 ONNX 模型配置与运行说明。
- [Spring AI RAG](https://docs.spring.io/spring-ai/reference/api/retrieval-augmented-generation.html)：RAG 流程与模块化能力参考。

## 文档解析与向量检索

- [Apache Tika Getting Started](https://tika.apache.org/3.2.3/gettingstarted.html)：常规 PDF/文档内容检测与提取参考。
- [Docling Documentation](https://docling-project.github.io/docling/)：复杂版面、表格、OCR 和文档转换能力参考。
- [pgvector](https://github.com/pgvector/pgvector)：PostgreSQL 向量类型、距离运算和索引能力参考。
- [OpenAI Embeddings Guide](https://platform.openai.com/docs/guides/embeddings)：OpenAI Embedding 模型与 API 行为参考。
- [Azure OpenAI Embeddings](https://learn.microsoft.com/azure/ai-foundry/openai/how-to/embeddings)：Azure deployment、Endpoint 和 Embedding 使用参考。
- [Ollama Embed API](https://docs.ollama.com/api/embed)：本地/私有 Ollama Embedding 服务契约参考。

## MCP 与第三方协议

- [MCP Specification](https://modelcontextprotocol.io/specification/2025-06-18)：MCP 2025-06-18 规范入口。
- [MCP Transports](https://modelcontextprotocol.io/specification/2025-06-18/basic/transports)：Streamable HTTP、会话、协议版本和安全注意事项。
- [MCP Tools](https://modelcontextprotocol.io/specification/2025-06-18/server/tools)：`tools/list`、`tools/call`、Schema、注解和列表变化通知。
- [OpenAPI Specification](https://spec.openapis.org/oas/latest.html)：HTTP Adapter 的契约导入参考。
- [gRPC Documentation](https://grpc.io/docs/)：gRPC Stub、Metadata、Deadline 与状态码参考。

## 安全、可访问性与可观测性

- [OWASP ASVS](https://owasp.org/www-project-application-security-verification-standard/)：应用安全验收基线。
- [OWASP Top 10 for LLM Applications](https://genai.owasp.org/llm-top-10/)：Prompt Injection、敏感信息、过度代理等 AI 风险参考。
- [W3C WCAG 2.2](https://www.w3.org/TR/WCAG22/)：前端可访问性 AA 目标。
- [W3C Trace Context](https://www.w3.org/TR/trace-context/)：跨 API、Agent 与 Connector 的 `traceparent` 传播。
- [OpenTelemetry Documentation](https://opentelemetry.io/docs/)：指标、日志和分布式追踪语义参考。

## 版本治理说明

- 文档中的 Java 17、Spring Boot 3.5.x 和 Spring AI 1.1.x 是本次产品基线，不表示实施时必须固定到某个补丁版本。
- 实施启动时选择当时仍受支持的补丁版本，锁定依赖清单并执行漏洞/许可证扫描。
- MCP 以 2025-06-18 规范为设计基线；Connector 必须协商协议版本，不假设所有第三方实现完全一致。
- OpenAI、Azure OpenAI、Cohere、Voyage、Jina、DashScope、Ollama 等模型能力和 API 可能变化，必须以实施时官方文档和契约测试为准。
