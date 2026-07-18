# workorder-ai

企业智能工单、RAG 与第三方工具编排平台产品规格仓库。

仓库已进入 Phase 1 实施阶段。当前代码完成 Java 17 / Spring Boot 3.5.x 的模块化单体工程基线、独立 API/Worker 启动入口和架构边界测试；业务能力仍以 [产品实施路线图](./prd/implementation-plan.md) 和 [架构决策记录](./prd/decision-log.md) 为准。Phase 0 证据见 [评审收口清单](./prd/phase-0-review-checklist.md)、[威胁模型](./prd/threat-model.md) 和 [数据处理与许可证基线](./prd/compliance-and-license-baseline.md)。

## 本地验证

前置条件：JDK 17。Maven 由仓库内 Wrapper 自动提供。

```bash
./mvnw verify
```

验证成功后会生成两个独立可执行制品：

```bash
java -jar applications/api/target/workorder-api-0.1.0-SNAPSHOT-exec.jar
java -jar applications/worker/target/workorder-worker-0.1.0-SNAPSHOT-exec.jar
```

完整的模块说明、运行方式和当前边界见 [开发指南](./docs/development.md)。
