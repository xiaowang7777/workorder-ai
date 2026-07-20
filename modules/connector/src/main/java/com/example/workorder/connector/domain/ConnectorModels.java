package com.example.workorder.connector.domain;

import java.time.Instant;
import java.util.List;
import java.util.Map;
import java.util.UUID;

/**
 * Connector 运行配置、发现快照和 Tool 发布版本分离，避免第三方定义变化影响正在执行的 Run。
 */
public final class ConnectorModels {

  private ConnectorModels() {
  }

  public enum ConnectorType { MCP_STREAMABLE_HTTP, HTTP, GRPC }

  public enum ConnectorStatus { DRAFT, READY, ACTIVE, DISABLED, RETIRED }

  public enum ConnectorHealthStatus { UNKNOWN, HEALTHY, DEGRADED, UNHEALTHY, DISABLED }

  public enum ConnectorSyncStatus { QUEUED, RUNNING, SUCCEEDED, FAILED, CANCELLED }

  public enum ConnectorTestStatus { QUEUED, RUNNING, SUCCEEDED, FAILED, CANCELLED }

  public enum ContractImportStatus { QUEUED, PARSING, VALIDATING, SUCCEEDED, FAILED, CANCELLED }

  public enum ConnectorSnapshotStatus { DRAFT, VALIDATING, READY, ACTIVE, REJECTED, RETIRED }

  public enum ToolCandidateReviewStatus { PENDING, APPROVED, REJECTED }

  public enum ToolStatus { DISCOVERED, DRAFT, TESTING, READY, ACTIVE, DISABLED, RETIRED }

  public enum EffectType { READ, WRITE, CRITICAL }

  public enum IdempotencyCapability { NONE, CLIENT_KEY, PROVIDER_KEY, QUERYABLE_OPERATION }

  public enum ApprovalMode { NONE, OPTIONAL, REQUIRED, DENY }

  public record Connector(
      UUID id, UUID tenantId, String name, String normalizedName, ConnectorType type,
      String baseUrl, String authType, String secretRef, ConnectorStatus status,
      ConnectorHealthStatus healthStatus, UUID activeSnapshotId, long version,
      Instant createdAt, Instant updatedAt, Instant retiredAt) {
  }

  public record ConnectorSync(
      UUID id, UUID tenantId, UUID connectorId, ConnectorSyncStatus status,
      int attempt, String failureSummary, Instant createdAt, Instant updatedAt, Instant completedAt) {
  }

  public record ConnectorTest(
      UUID id, UUID tenantId, UUID connectorId, ConnectorTestStatus status,
      String phase, Long latencyMillis, String failureSummary,
      Instant createdAt, Instant updatedAt, Instant completedAt) {
  }

  public record ContractArtifact(
      UUID id, UUID tenantId, UUID connectorId, String artifactType,
      String storageObjectId, String contentHash, String scanStatus,
      Instant createdAt, Instant deletedAt) {
  }

  public record ContractImport(
      UUID id, UUID tenantId, UUID connectorId, UUID contractArtifactId,
      String sourceType, ContractImportStatus status, Map<String, Object> mappingOptions,
      Map<String, Object> resultSummary, String failureSummary,
      Instant createdAt, Instant updatedAt, Instant completedAt) {
  }

  public record ConnectorSnapshot(
      UUID id, UUID tenantId, UUID connectorId, long sequence, String definitionSetHash,
      ConnectorSnapshotStatus status, Map<String, Object> reviewSummary,
      Instant createdAt, Instant publishedAt) {
  }

  public record ConnectorSnapshotToolVersion(
      UUID id, UUID tenantId, UUID connectorSnapshotId, UUID toolVersionId,
      int ordinal, String definitionHash, Instant addedAt) {
  }

  public record ToolCandidateReview(
      UUID id, UUID tenantId, UUID connectorSnapshotId, String sourceToolRef,
      ToolCandidateReviewStatus status, EffectType effectType,
      IdempotencyCapability idempotencyCapability, String evidenceRef,
      UUID reviewerId, Instant reviewedAt) {
  }

  public record ToolDefinition(
      UUID id, UUID tenantId, UUID connectorId, String sourceName, String platformName,
      ToolStatus status, Instant emergencyDisabledAt, long version,
      Instant createdAt, Instant updatedAt) {
  }

  public record ToolVersion(
      UUID id, UUID tenantId, UUID toolId, long versionNumber,
      Map<String, Object> inputSchema, Map<String, Object> outputSchema,
      String definitionHash, UUID sourceSnapshotId, EffectType effectType,
      IdempotencyCapability idempotencyCapability, Map<String, Object> approvalContract,
      String evidenceRef, UUID reviewedBy, Instant createdAt) {
  }

  public record ToolPolicyVersion(
      UUID id, UUID tenantId, UUID toolId, long versionNumber, String risk,
      ApprovalMode minimumApprovalMode, List<String> roles, Map<String, Object> retryPolicy,
      Map<String, Object> resultRules, String contentHash, Instant createdAt,
      Instant publishedAt) {
  }

  public record ToolEmergencyReview(
      UUID id, UUID tenantId, UUID toolId, String rootCause, String impact,
      String recoveryProposal, String status, UUID reviewerId,
      Instant createdAt, Instant reviewedAt) {
  }
}
