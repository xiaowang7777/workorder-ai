package com.example.workorder.config.domain;

import com.example.workorder.common.domain.DomainTypes.ActorRef;
import com.example.workorder.common.domain.DomainTypes.Failure;
import com.example.workorder.common.domain.DomainTypes.ObjectRef;

import java.time.Instant;
import java.util.List;
import java.util.Map;
import java.util.UUID;

/**
 * 平台级配置、审计和异步投影集中表达为事实模型，避免把可查询投影误当成各领域权威状态。
 */
public final class PlatformModels {

  private PlatformModels() {
  }

  public enum VersionStatus { DRAFT, TESTING, READY, ACTIVE, RETIRED }

  public enum PromptTestStatus { QUEUED, RUNNING, SUCCEEDED, FAILED, CANCELLED }

  public enum OutboxStatus { PENDING, PUBLISHING, PUBLISHED, FAILED, DEAD }

  public enum OperationStatus {
    QUEUED, RUNNING, WAITING_INPUT, WAITING_APPROVAL, SUCCEEDED, FAILED, CANCELLED
  }

  public enum NotificationSeverity { INFO, WARNING, ERROR, CRITICAL }

  public enum EmailDeliveryState { NOT_REQUESTED, PENDING, SENT, FAILED, SUPPRESSED }

  public enum ExportStatus { QUEUED, RUNNING, READY, EXPIRED, FAILED, CANCELLED }

  public record AuditEvent(
      UUID id, UUID tenantId, ActorRef actor, String action, ObjectRef object,
      String result, Map<String, Object> changes, Instant occurredAt, String traceId,
      String integrityHash, String previousIntegrityHash) {
  }

  public record ConfigVersion(
      UUID id, UUID tenantId, String type, String name, long versionNumber,
      VersionStatus status, Map<String, Object> nonSecretConfig, String secretRef,
      String contentHash, Instant createdAt, Instant activatedAt, Instant retiredAt) {
  }

  public record PromptVersion(
      UUID id, UUID tenantId, String name, long versionNumber, String schemaVersion,
      String contentRef, String contentHash, VersionStatus status,
      Instant createdAt, Instant activeAt, Instant retiredAt) {
  }

  public record PromptTest(
      UUID id, UUID tenantId, UUID promptVersionId, String contentHash,
      String evaluationPolicyVersion, PromptTestStatus status, Map<String, Object> metrics,
      String failureSummary, Instant createdAt, Instant completedAt) {
  }

  public record OutboxEvent(
      UUID id, UUID tenantId, String aggregateType, UUID aggregateId, String eventType,
      String schemaVersion, String payloadRef, OutboxStatus status, int attempts,
      Instant nextAttemptAt, Instant createdAt, Instant publishedAt) {
  }

  public record Operation(
      UUID id, UUID tenantId, String type, String objectType, UUID objectId,
      OperationStatus status, String phase, Map<String, Object> progressEvidence,
      String resultRef, Failure error, Instant startedAt, Instant completedAt,
      Instant createdAt, Instant updatedAt) {
  }

  public record SearchQuery(
      UUID id, UUID tenantId, UUID actorId, List<String> types, String queryHash,
      Map<String, Object> filters, List<ObjectRef> resultRefs,
      Instant createdAt, Instant expiresAt) {
  }

  public record Notification(
      UUID id, UUID tenantId, UUID recipientId, String type, ObjectRef objectRef,
      NotificationSeverity severity, Instant readAt, EmailDeliveryState emailDeliveryState,
      String templateVersion, String deduplicationKey, Instant createdAt) {
  }

  public record Export(
      UUID id, UUID tenantId, String exportType, Map<String, Object> scope,
      List<String> fields, String purpose, String timezone, String watermarkPolicy,
      ExportStatus status, String objectRef, Instant expiresAt,
      Instant createdAt, Instant updatedAt) {
  }
}
