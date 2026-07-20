package com.example.workorder.architecture;

import java.io.IOException;
import java.nio.file.Files;
import java.nio.file.Path;
import java.util.HashSet;
import java.util.List;
import java.util.Map;
import java.util.Set;
import java.util.regex.Pattern;

/**
 * Docker 不可用时仍需验证模型与迁移的结构完整性；该入口只做静态门禁，不能替代真实 PostgreSQL 执行。
 */
public final class DomainPersistenceStaticVerifier {

  private static final Map<String, List<String>> RECORDS = Map.of(
      "com.example.workorder.security.domain.IdentityModels", List.of(
          "Tenant", "User", "TenantMembership", "TenantMembershipRole", "Role",
          "GroupRoleMapping", "UserPreference"),
      "com.example.workorder.ticket.domain.TicketModels", List.of(
          "TicketQueue", "TicketTeam", "Ticket", "TicketExternalReference", "TicketMessage",
          "TicketEvent", "Attachment", "UploadSession"),
      "com.example.workorder.knowledge.domain.KnowledgeModels", List.of(
          "KnowledgeBase", "KnowledgeBaseVersion", "KnowledgeBaseDocumentVersion",
          "KnowledgeBaseVersionProfile", "KnowledgeDocument", "DocumentVersion",
          "ParsedArtifact", "ParsedPage", "DocumentChunk", "ProcessingRun",
          "EmbeddingIndexVersion", "EmbeddingVector"),
      "com.example.workorder.model.domain.ModelProfileModels", List.of(
          "ChatModelProfile", "EmbeddingProfile", "ParserProfile", "ProfileTest"),
      "com.example.workorder.agent.domain.AgentModels", List.of(
          "AgentRun", "AgentKnowledgeSnapshot", "ActionPlanSnapshot", "AgentCheckpoint",
          "KnowledgeCitation", "RetrievalQuery", "ToolCatalogSnapshot",
          "ToolCatalogSnapshotMember", "PolicySnapshot", "PolicySnapshotMember"),
      "com.example.workorder.connector.domain.ConnectorModels", List.of(
          "Connector", "ConnectorSync", "ConnectorSnapshot", "ConnectorSnapshotToolVersion",
          "ToolCandidateReview", "ToolDefinition", "ToolVersion", "ToolPolicyVersion"),
      "com.example.workorder.execution.domain.ExecutionModels", List.of(
          "Approval", "ApprovalObservation", "ToolExecution", "IdempotencyRecord"),
      "com.example.workorder.config.domain.PlatformModels", List.of(
          "AuditEvent", "ConfigVersion", "PromptVersion", "PromptTest", "OutboxEvent",
          "Operation", "SearchQuery", "Notification", "Export"));

  private static final Map<String, Set<String>> STATES = Map.ofEntries(
      Map.entry("com.example.workorder.ticket.domain.TicketModels$TicketStatus", Set.of(
          "OPEN", "TRIAGING", "WAITING_INFO", "PLAN_READY", "WAITING_APPROVAL", "EXECUTING",
          "VERIFYING", "RESOLVED", "FAILED", "ESCALATED", "REJECTED", "CLOSED")),
      Map.entry("com.example.workorder.agent.domain.AgentModels$AgentRunStatus", Set.of(
          "QUEUED", "RUNNING", "WAITING_INFO", "WAITING_APPROVAL", "CANCELLING",
          "SUCCEEDED", "FAILED", "REJECTED", "CANCELLED")),
      Map.entry("com.example.workorder.execution.domain.ExecutionModels$ApprovalStatus", Set.of(
          "SUBMITTING", "PENDING", "APPROVED", "REJECTED", "EXPIRED", "CANCELLED", "UNKNOWN", "STALE")),
      Map.entry("com.example.workorder.execution.domain.ExecutionModels$ToolExecutionStatus", Set.of(
          "PENDING_POLICY", "WAITING_APPROVAL", "READY", "EXECUTING", "SUCCEEDED", "FAILED",
          "UNKNOWN", "REJECTED", "CANCELLED")),
      Map.entry("com.example.workorder.knowledge.domain.KnowledgeModels$KnowledgeBaseVersionStatus", Set.of(
          "DRAFT", "BUILDING", "VALIDATING", "READY", "ACTIVE", "FAILED", "RETIRED")),
      Map.entry("com.example.workorder.knowledge.domain.KnowledgeModels$DocumentVersionStatus", Set.of(
          "RECEIVED", "PROCESSING", "READY", "FAILED", "DISABLED", "RETIRED")),
      Map.entry("com.example.workorder.knowledge.domain.KnowledgeModels$ProcessingRunStatus", Set.of(
          "QUEUED", "SCANNING", "PARSING", "CHUNKING", "EMBEDDING", "INDEXING",
          "VALIDATING", "SUCCEEDED", "FAILED", "CANCELLED")),
      Map.entry("com.example.workorder.connector.domain.ConnectorModels$ConnectorStatus", Set.of(
          "DRAFT", "READY", "ACTIVE", "DISABLED", "RETIRED")),
      Map.entry("com.example.workorder.model.domain.ModelProfileModels$ProfileStatus", Set.of(
          "DRAFT", "VALIDATING", "READY", "ACTIVE", "DEGRADED", "DISABLED", "RETIRED")),
      Map.entry("com.example.workorder.config.domain.PlatformModels$OperationStatus", Set.of(
          "QUEUED", "RUNNING", "WAITING_INPUT", "WAITING_APPROVAL", "SUCCEEDED", "FAILED", "CANCELLED")));

  private static final Pattern CREATE_TABLE = Pattern.compile("(?im)^CREATE TABLE ([a-z_]+) ");
  private static final Pattern PRD_ENDPOINT = Pattern.compile("^\\| (GET|POST|PATCH|PUT|DELETE) \\| `([^`]+)` \\|");
  private static final Pattern OPENAPI_PATH = Pattern.compile("^  (/[^:]+):$");
  private static final Pattern OPENAPI_METHOD = Pattern.compile("^    (get|post|patch|put|delete):$");

  private DomainPersistenceStaticVerifier() {
  }

  public static void main(String[] args) throws Exception {
    verifyRecords();
    verifyStates();
    verifyMigrations(repositoryRoot().resolve("applications/api/src/main/resources/db/migration"));
    verifyOpenApi(repositoryRoot());
    System.out.println("领域模型与迁移静态验证通过");
  }

  private static void verifyRecords() throws Exception {
    for (var entry : RECORDS.entrySet()) {
      var nested = Set.of(Class.forName(entry.getKey()).getDeclaredClasses());
      for (var name : entry.getValue()) {
        var type = nested.stream().filter(candidate -> candidate.getSimpleName().equals(name))
            .findFirst().orElseThrow(() -> new IllegalStateException(entry.getKey() + " 缺少 " + name));
        require(type.isRecord(), type.getName() + " 必须是 record");
        var fields = Set.of(type.getRecordComponents()).stream().map(component -> component.getName()).toList();
        require(fields.contains("id") && fields.contains("tenantId"), type.getName() + " 缺少租户范围字段");
      }
    }
  }

  private static void verifyStates() throws Exception {
    for (var entry : STATES.entrySet()) {
      var type = Class.forName(entry.getKey());
      var actual = new HashSet<String>();
      for (var constant : type.getEnumConstants()) {
        actual.add(constant.toString());
      }
      require(actual.equals(entry.getValue()), entry.getKey() + " 状态与 PRD 不一致");
    }
  }

  private static void verifyMigrations(Path directory) throws IOException {
    var migrations = Files.list(directory).sorted().toList();
    require(migrations.size() == 6, "必须包含六个迁移");

    var tables = new HashSet<String>();
    var allSql = new StringBuilder();
    for (var index = 0; index < migrations.size(); index++) {
      var migration = migrations.get(index);
      require(migration.getFileName().toString().startsWith("V" + (index + 1) + "__"), "迁移版本不连续: " + migration);
      var sql = Files.readString(migration);
      allSql.append(sql).append('\n');
      var matcher = CREATE_TABLE.matcher(sql);
      while (matcher.find()) {
        require(tables.add(matcher.group(1)), "重复建表: " + matcher.group(1));
      }
    }

    var sql = allSql.toString();
    require(tables.size() >= 55, "领域表数量异常: " + tables.size());
    require(sql.contains("CREATE EXTENSION IF NOT EXISTS vector"), "缺少 pgvector 扩展");
    require(sql.contains("vector_dims(embedding) = dimensions"), "缺少向量维度约束");
    require(sql.contains("UNIQUE NULLS NOT DISTINCT"), "缺少通用幂等空值一致性约束");
    require(sql.contains("uq_approvals_current"), "缺少当前审批唯一约束");
    require(sql.contains("ck_tool_policies_critical_deny"), "缺少 CRITICAL Tool 禁止执行约束");
    require(!sql.contains("tenant_id, tenant_id"), "存在无效的重复租户外键列");
  }

  private static void verifyOpenApi(Path root) throws IOException {
    var expected = new HashSet<String>();
    for (var line : Files.readAllLines(root.resolve("prd/api-and-data-contract.md"))) {
      var matcher = PRD_ENDPOINT.matcher(line);
      if (matcher.find()) {
        expected.add(matcher.group(1).toLowerCase() + " " + matcher.group(2));
      }
    }

    var actual = new HashSet<String>();
    var operationIds = new HashSet<String>();
    var parameterDefinitions = new HashSet<String>();
    var pathParameters = new HashSet<String>();
    String currentPath = null;
    for (var line : Files.readAllLines(root.resolve("spec/openapi.yaml"))) {
      var pathMatcher = OPENAPI_PATH.matcher(line);
      if (pathMatcher.matches()) {
        currentPath = pathMatcher.group(1);
        var parameterMatcher = Pattern.compile("\\{([^}]+)}").matcher(currentPath);
        while (parameterMatcher.find()) {
          pathParameters.add(parameterMatcher.group(1));
        }
        continue;
      }
      var methodMatcher = OPENAPI_METHOD.matcher(line);
      if (currentPath != null && methodMatcher.matches()) {
        actual.add(methodMatcher.group(1) + " " + currentPath);
      }
      if (line.startsWith("      operationId: ")) {
        require(operationIds.add(line.substring("      operationId: ".length()).trim()), "OpenAPI operationId 重复");
      }
      var definitionMatcher = Pattern.compile("^    ([A-Za-z][A-Za-z0-9]+): \\{ name:").matcher(line);
      if (definitionMatcher.find()) {
        parameterDefinitions.add(definitionMatcher.group(1));
      }
      if (line.equals("components:")) {
        currentPath = null;
      }
    }

    require(expected.size() == 173, "PRD API 数量变化，需重新审查生成器: " + expected.size());
    require(actual.equals(expected), "OpenAPI 与 PRD 方法/路径集合不一致");
    require(operationIds.size() == expected.size(), "OpenAPI operationId 数量不一致");
    require(parameterDefinitions.containsAll(pathParameters), "OpenAPI 存在未定义路径参数");
  }

  private static Path repositoryRoot() {
    var current = Path.of("").toAbsolutePath().normalize();
    while (current != null && !Files.isDirectory(current.resolve("prd"))) {
      current = current.getParent();
    }
    if (current == null) {
      throw new IllegalStateException("无法定位仓库根目录");
    }
    return current;
  }

  private static void require(boolean condition, String message) {
    if (!condition) {
      throw new IllegalStateException(message);
    }
  }
}
