package com.example.workorder.architecture;

import org.junit.jupiter.api.Test;

import java.util.List;
import java.util.Map;
import java.util.Set;

import static org.assertj.core.api.Assertions.assertThat;

class DomainPersistenceContractTest {

  private static final Map<String, List<String>> DOMAIN_RECORDS = Map.of(
      "com.example.workorder.security.domain.IdentityModels", List.of(
          "Tenant", "User", "TenantMembership", "TenantMembershipRole", "Role",
          "GroupRoleMapping", "IdentitySource", "IdentityGroup", "IdentitySync", "UserPreference"),
      "com.example.workorder.ticket.domain.TicketModels", List.of(
          "TicketQueue", "TicketTeam", "Ticket", "TicketExternalReference", "TicketMessage",
          "TicketEvent", "Attachment", "UploadSession"),
      "com.example.workorder.knowledge.domain.KnowledgeModels", List.of(
          "KnowledgeBase", "KnowledgeBaseVersion", "KnowledgeBaseDocumentVersion",
          "KnowledgeBaseVersionProfile", "KnowledgeDocument", "DocumentVersion", "ParsedArtifact", "ParsedPage",
          "DocumentChunk", "DocumentQualityReview", "ProcessingRun", "EmbeddingIndexVersion", "EmbeddingVector"),
      "com.example.workorder.model.domain.ModelProfileModels", List.of(
          "ChatModelProfile", "EmbeddingProfile", "ParserProfile", "ProfileTest"),
      "com.example.workorder.agent.domain.AgentModels", List.of(
          "AgentRun", "AgentKnowledgeSnapshot", "ActionPlanSnapshot", "AgentCheckpoint", "KnowledgeCitation",
          "RetrievalQuery", "ToolCatalogSnapshot", "ToolCatalogSnapshotMember",
          "PolicySnapshot", "PolicySnapshotMember"),
      "com.example.workorder.connector.domain.ConnectorModels", List.of(
          "Connector", "ConnectorSync", "ConnectorSnapshot", "ConnectorSnapshotToolVersion",
          "ConnectorTest", "ContractArtifact", "ContractImport", "ToolCandidateReview",
          "ToolDefinition", "ToolVersion", "ToolPolicyVersion", "ToolEmergencyReview"),
      "com.example.workorder.execution.domain.ExecutionModels", List.of(
          "Approval", "ApprovalObservation", "ToolExecution", "ExecutionReconciliation", "IdempotencyRecord"),
      "com.example.workorder.config.domain.PlatformModels", List.of(
          "AuditEvent", "ConfigVersion", "PromptVersion", "PromptTest", "OutboxEvent",
          "Operation", "SearchQuery", "Notification", "Export"));

  private static final Map<String, Set<String>> AUTHORITATIVE_STATES = Map.ofEntries(
      Map.entry("com.example.workorder.ticket.domain.TicketModels$TicketStatus", Set.of(
          "OPEN", "TRIAGING", "WAITING_INFO", "PLAN_READY", "WAITING_APPROVAL", "EXECUTING",
          "VERIFYING", "RESOLVED", "FAILED", "ESCALATED", "REJECTED", "CLOSED")),
      Map.entry("com.example.workorder.ticket.domain.TicketModels$TicketPriority", Set.of(
          "LOW", "MEDIUM", "HIGH", "URGENT")),
      Map.entry("com.example.workorder.ticket.domain.TicketModels$MessageType", Set.of(
          "USER_MESSAGE", "STAFF_REPLY", "INTERNAL_NOTE", "AGENT_MESSAGE", "SYSTEM_NOTICE")),
      Map.entry("com.example.workorder.ticket.domain.TicketModels$MessageVisibility", Set.of(
          "REQUESTER_VISIBLE", "INTERNAL")),
      Map.entry("com.example.workorder.agent.domain.AgentModels$AgentRunStatus", Set.of(
          "QUEUED", "RUNNING", "WAITING_INFO", "WAITING_APPROVAL", "CANCELLING",
          "SUCCEEDED", "FAILED", "REJECTED", "CANCELLED")),
      Map.entry("com.example.workorder.agent.domain.AgentModels$AgentTrigger", Set.of(
          "USER_REQUEST", "STAFF_REQUEST", "AUTOMATION", "RETRY")),
      Map.entry("com.example.workorder.execution.domain.ExecutionModels$ApprovalStatus", Set.of(
          "SUBMITTING", "PENDING", "APPROVED", "REJECTED", "EXPIRED", "CANCELLED",
          "UNKNOWN", "STALE")),
      Map.entry("com.example.workorder.execution.domain.ExecutionModels$ToolExecutionStatus", Set.of(
          "PENDING_POLICY", "WAITING_APPROVAL", "READY", "EXECUTING", "SUCCEEDED", "FAILED",
          "UNKNOWN", "REJECTED", "CANCELLED")),
      Map.entry("com.example.workorder.connector.domain.ConnectorModels$ToolStatus", Set.of(
          "DISCOVERED", "DRAFT", "TESTING", "READY", "ACTIVE", "DISABLED", "RETIRED")),
      Map.entry("com.example.workorder.knowledge.domain.KnowledgeModels$KnowledgeBaseVersionStatus", Set.of(
          "DRAFT", "BUILDING", "VALIDATING", "READY", "ACTIVE", "FAILED", "RETIRED")),
      Map.entry("com.example.workorder.config.domain.PlatformModels$VersionStatus", Set.of(
          "DRAFT", "TESTING", "READY", "ACTIVE", "RETIRED")),
      Map.entry("com.example.workorder.config.domain.PlatformModels$PromptTestStatus", Set.of(
          "QUEUED", "RUNNING", "SUCCEEDED", "FAILED", "CANCELLED")),
      Map.entry("com.example.workorder.knowledge.domain.KnowledgeModels$DocumentVersionStatus", Set.of(
          "RECEIVED", "PROCESSING", "READY", "FAILED", "DISABLED", "RETIRED")),
      Map.entry("com.example.workorder.knowledge.domain.KnowledgeModels$DocumentQualityReviewStatus", Set.of(
          "NOT_REQUIRED", "NEEDS_REVIEW", "APPROVED", "REJECTED")),
      Map.entry("com.example.workorder.knowledge.domain.KnowledgeModels$IndexCompatibilityStatus", Set.of(
          "OK", "REBUILD_REQUIRED")),
      Map.entry("com.example.workorder.knowledge.domain.KnowledgeModels$ProcessingRunStatus", Set.of(
          "QUEUED", "SCANNING", "PARSING", "CHUNKING", "EMBEDDING", "INDEXING",
          "VALIDATING", "SUCCEEDED", "FAILED", "CANCELLED")),
      Map.entry("com.example.workorder.knowledge.domain.KnowledgeModels$IndexVersionStatus", Set.of(
          "BUILDING", "VALIDATING", "READY", "ACTIVE", "FAILED", "RETIRED")),
      Map.entry("com.example.workorder.ticket.domain.TicketModels$UploadSessionStatus", Set.of(
          "CREATED", "UPLOADING", "UPLOADED", "VERIFYING", "CONFIRMED", "REJECTED",
          "EXPIRED", "ABORTED")),
      Map.entry("com.example.workorder.connector.domain.ConnectorModels$ConnectorStatus", Set.of(
          "DRAFT", "READY", "ACTIVE", "DISABLED", "RETIRED")),
      Map.entry("com.example.workorder.connector.domain.ConnectorModels$ConnectorType", Set.of(
          "MCP_STREAMABLE_HTTP", "HTTP", "GRPC")),
      Map.entry("com.example.workorder.connector.domain.ConnectorModels$ConnectorHealthStatus", Set.of(
          "UNKNOWN", "HEALTHY", "DEGRADED", "UNHEALTHY", "DISABLED")),
      Map.entry("com.example.workorder.connector.domain.ConnectorModels$ConnectorSyncStatus", Set.of(
          "QUEUED", "RUNNING", "SUCCEEDED", "FAILED", "CANCELLED")),
      Map.entry("com.example.workorder.connector.domain.ConnectorModels$ConnectorSnapshotStatus", Set.of(
          "DRAFT", "VALIDATING", "READY", "ACTIVE", "REJECTED", "RETIRED")),
      Map.entry("com.example.workorder.model.domain.ModelProfileModels$ProfileStatus", Set.of(
          "DRAFT", "VALIDATING", "READY", "ACTIVE", "DEGRADED", "DISABLED", "RETIRED")),
      Map.entry("com.example.workorder.model.domain.ModelProfileModels$ProfileTestStatus", Set.of(
          "QUEUED", "RUNNING", "SUCCEEDED", "FAILED", "CANCELLED")),
      Map.entry("com.example.workorder.config.domain.PlatformModels$OperationStatus", Set.of(
          "QUEUED", "RUNNING", "WAITING_INPUT", "WAITING_APPROVAL", "SUCCEEDED", "FAILED",
          "CANCELLED")),
      Map.entry("com.example.workorder.config.domain.PlatformModels$ExportStatus", Set.of(
          "QUEUED", "RUNNING", "READY", "EXPIRED", "FAILED", "CANCELLED")));

  private static final List<String> MIGRATIONS = List.of(
      "db/migration/V1__identity_and_tenant.sql",
      "db/migration/V2__ticket_domain.sql",
      "db/migration/V3__knowledge_and_model_domain.sql",
      "db/migration/V4__agent_domain.sql",
      "db/migration/V5__connector_and_execution_domain.sql",
      "db/migration/V6__platform_facts.sql");

  @Test
  void declaresEveryPrdDomainEntityAsAStableRecord() throws Exception {
    for (var boundary : DOMAIN_RECORDS.entrySet()) {
      var container = Class.forName(boundary.getKey());
      var nestedTypes = Set.of(container.getDeclaredClasses());

      for (var recordName : boundary.getValue()) {
        var recordType = nestedTypes.stream()
            .filter(type -> type.getSimpleName().equals(recordName))
            .findFirst()
            .orElseThrow(() -> new AssertionError(boundary.getKey() + " 缺少 " + recordName));
        assertThat(recordType.isRecord()).as(recordType.getName()).isTrue();
        assertThat(recordType.getRecordComponents())
            .extracting(component -> component.getName())
            .contains("id", "tenantId");
      }
    }
  }

  @Test
  void keepsPrdStatusRegistriesAuthoritative() throws Exception {
    for (var expected : AUTHORITATIVE_STATES.entrySet()) {
      var enumType = Class.forName(expected.getKey());
      assertThat(enumType.isEnum()).as(expected.getKey()).isTrue();
      assertThat(enumType.getEnumConstants())
          .extracting(Object::toString)
          .containsExactlyInAnyOrderElementsOf(expected.getValue());
    }
  }

  @Test
  void packagesTheOrderedFlywayMigrationSet() {
    var classLoader = Thread.currentThread().getContextClassLoader();
    for (var migration : MIGRATIONS) {
      // 迁移必须进入应用制品，避免测试只验证仓库文件却遗漏运行时 classpath。
      assertThat(classLoader.getResource(migration)).as(migration).isNotNull();
    }
  }
}
