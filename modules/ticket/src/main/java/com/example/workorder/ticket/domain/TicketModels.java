package com.example.workorder.ticket.domain;

import com.example.workorder.common.domain.DomainTypes.ActorRef;

import java.time.Instant;
import java.util.List;
import java.util.Map;
import java.util.UUID;

/**
 * 工单变更事实与当前投影分开建模，使后续状态机实现不能通过覆盖当前行抹掉审计证据。
 */
public final class TicketModels {

  private TicketModels() {
  }

  public enum TicketStatus {
    OPEN, TRIAGING, WAITING_INFO, PLAN_READY, WAITING_APPROVAL, EXECUTING,
    VERIFYING, RESOLVED, FAILED, ESCALATED, REJECTED, CLOSED
  }

  public enum TicketPriority { LOW, MEDIUM, HIGH, URGENT }

  public enum QueueStatus { ACTIVE, DISABLED }

  public enum MessageType { USER_MESSAGE, STAFF_REPLY, INTERNAL_NOTE, AGENT_MESSAGE, SYSTEM_NOTICE }

  public enum MessageVisibility { REQUESTER_VISIBLE, INTERNAL }

  public enum ScanStatus { PENDING, CLEAN, INFECTED, FAILED }

  public enum UploadSessionStatus {
    CREATED, UPLOADING, UPLOADED, VERIFYING, CONFIRMED, REJECTED, EXPIRED, ABORTED
  }

  public record TicketQueue(
      UUID id, UUID tenantId, String name, String normalizedName,
      Map<String, Object> memberPolicy, QueueStatus status, long version,
      Instant createdAt, Instant updatedAt) {
  }

  public record TicketTeam(
      UUID id, UUID tenantId, String name, String normalizedName,
      Map<String, Object> memberPolicy, QueueStatus status, long version,
      Instant createdAt, Instant updatedAt) {
  }

  public record Ticket(
      UUID id, UUID tenantId, String number, String title, String description,
      TicketStatus status, TicketPriority priority, UUID requesterId, UUID queueId,
      UUID teamId, UUID assigneeId, String category, List<UUID> externalReferenceIds,
      List<String> labels, Map<String, Object> customFields, long version,
      Instant createdAt, Instant updatedAt, Instant resolvedAt, Instant closedAt, Instant deletedAt) {
  }

  public record TicketExternalReference(
      UUID id, UUID tenantId, UUID ticketId, String type, String valueHash,
      String displayValue, String sensitivity, Instant createdAt) {
  }

  public record TicketMessage(
      UUID id, UUID tenantId, UUID ticketId, long sequence, MessageType type,
      MessageVisibility visibility, String content, ActorRef author, Instant createdAt) {
  }

  public record TicketEvent(
      UUID id, UUID tenantId, UUID ticketId, long sequence, String eventType,
      TicketStatus fromStatus, TicketStatus toStatus, Map<String, Object> payload,
      ActorRef actor, Instant occurredAt) {
  }

  public record Attachment(
      UUID id, UUID tenantId, UUID ticketId, String storageObjectId, String fileName,
      String mediaType, long size, String contentHash, ScanStatus scanStatus,
      Instant createdAt, Instant deletedAt) {
  }

  public record UploadSession(
      UUID id, UUID tenantId, String targetType, UUID provisionalTargetId,
      String validationPolicyVersion, UploadSessionStatus status, String expectedHash,
      String observedHash, String observedMediaType, String storageTempRef,
      Instant expiresAt, Instant createdAt, Instant updatedAt) {
  }
}
