package com.example.workorder.agent.domain;

import com.example.workorder.common.domain.DomainTypes.Failure;
import com.example.workorder.common.domain.DomainTypes.PageRange;

import java.time.Instant;
import java.util.List;
import java.util.Map;
import java.util.UUID;

/**
 * Run 绑定不可变快照和只追加 Checkpoint，确保恢复时不会静默使用后来发布的模型、知识或工具。
 */
public final class AgentModels {

  private AgentModels() {
  }

  public enum AgentRunStatus {
    QUEUED, RUNNING, WAITING_INFO, WAITING_APPROVAL, CANCELLING,
    SUCCEEDED, FAILED, REJECTED, CANCELLED
  }

  public enum AgentTrigger { USER_REQUEST, STAFF_REQUEST, AUTOMATION, RETRY }

  public record AgentRun(
      UUID id, UUID tenantId, UUID ticketId, AgentRunStatus status, String phase,
      AgentTrigger trigger, UUID promptVersionId, UUID chatModelProfileId,
      UUID toolCatalogSnapshotId, UUID policySnapshotId, List<UUID> knowledgeSnapshotIds,
      long checkpointVersion, Map<String, Object> usage, Failure failure,
      Instant nextAttemptAt, Instant createdAt, Instant updatedAt, Instant completedAt) {
  }

  public record AgentKnowledgeSnapshot(
      UUID id, UUID tenantId, UUID agentRunId, UUID knowledgeBaseVersionId,
      UUID indexVersionId, String retrievalConfigHash, int ordinal, Instant createdAt) {
  }

  public record ActionPlanSnapshot(
      UUID id, UUID tenantId, UUID agentRunId, long planVersion, String schemaVersion,
      Map<String, Object> content, String contentHash, Instant createdAt) {
  }

  public record AgentCheckpoint(
      UUID id, UUID tenantId, UUID agentRunId, long sequence, String phase,
      String stateRef, String stateHash, Instant createdAt) {
  }

  public record KnowledgeCitation(
      UUID id, UUID tenantId, UUID agentRunId, UUID chunkId, UUID documentVersionId,
      PageRange pageRange, String excerptHash, Instant createdAt) {
  }

  public record RetrievalQuery(
      UUID id, UUID tenantId, UUID agentRunId, UUID snapshotId, String queryHash,
      Map<String, Object> filters, List<UUID> resultRefs, long latencyMillis,
      Map<String, String> modelVersions, Instant createdAt, Instant expiresAt) {
  }

  public record ToolCatalogSnapshot(
      UUID id, UUID tenantId, String contentHash, List<UUID> toolVersionRefs,
      Instant createdAt) {
  }

  public record ToolCatalogSnapshotMember(
      UUID id, UUID tenantId, UUID snapshotId, UUID toolVersionId,
      int ordinal, String definitionHash, Instant addedAt) {
  }

  public record PolicySnapshot(
      UUID id, UUID tenantId, String contentHash, List<UUID> policyVersionRefs,
      Instant createdAt) {
  }

  public record PolicySnapshotMember(
      UUID id, UUID tenantId, UUID snapshotId, UUID policyVersionId,
      int ordinal, String contentHash, Instant addedAt) {
  }
}
