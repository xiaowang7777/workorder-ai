package com.example.workorder.execution.domain;

import com.example.workorder.common.domain.DomainTypes.ActorRef;
import com.example.workorder.common.domain.DomainTypes.Failure;

import java.time.Instant;
import java.util.UUID;

/**
 * 审批观测与执行当前投影分开保存，保证第三方事实可以只追加追溯，平台不会成为审批决定源。
 */
public final class ExecutionModels {

  private ExecutionModels() {
  }

  public enum ApprovalStatus { SUBMITTING, PENDING, APPROVED, REJECTED, EXPIRED, CANCELLED, UNKNOWN, STALE }

  public enum ToolExecutionStatus {
    PENDING_POLICY, WAITING_APPROVAL, READY, EXECUTING, SUCCEEDED, FAILED,
    UNKNOWN, REJECTED, CANCELLED
  }

  public enum IdempotencyStatus { PROCESSING, SUCCEEDED, FAILED, EXPIRED }

  public record Approval(
      UUID id, UUID tenantId, UUID executionId, UUID connectorId, String provider, String externalApprovalId,
      int attempt, boolean current, ApprovalStatus status, String argumentHash, String expectedEffectHash,
      UUID toolVersionId, UUID policyVersionId, ActorRef actorRef, UUID ticketId,
      Instant expiresAt, String evidenceHash, Instant lastQueriedAt, Instant createdAt) {
  }

  /**
   * 每次主动查询都形成独立观测，避免覆盖第三方状态变化和决定证据。
   */
  public record ApprovalObservation(
      UUID id, UUID tenantId, UUID approvalId, ApprovalStatus observedStatus,
      String evidenceHash, String decisionSummary, Instant observedAt) {
  }

  public record ToolExecution(
      UUID id, UUID tenantId, UUID agentRunId, UUID ticketId, UUID toolVersionId,
      UUID policyVersionId, String actionScope, ToolExecutionStatus status,
      String argumentHash, String expectedEffectHash, String argumentsRef, String resultRef,
      String idempotencyKey, String traceId, String upstreamOperationId, Failure failure,
      Instant nextAttemptAt, Instant createdAt, Instant updatedAt, Instant completedAt) {
  }

  /**
   * UNKNOWN 只能通过只读核对形成新事实，不能覆盖原执行或复用普通重试入口。
   */
  public record ExecutionReconciliation(
      UUID id, UUID tenantId, UUID executionId, String status,
      String upstreamOperationId, String evidenceHash, String resultSummary,
      Instant createdAt, Instant completedAt) {
  }

  public record IdempotencyRecord(
      UUID id, UUID tenantId, String scope, UUID toolVersionId, String actionScope,
      String key, String requestHash, IdempotencyStatus status, String responseRef,
      Instant expiresAt, Instant createdAt, Instant updatedAt) {
  }
}
