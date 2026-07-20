package com.example.workorder.security.domain;

import java.time.Instant;
import java.util.List;
import java.util.Map;
import java.util.UUID;

/**
 * 身份模型只保存授权所需的稳定事实，不持久化上游 Token，避免认证材料扩散到业务数据面。
 */
public final class IdentityModels {

  private IdentityModels() {
  }

  public enum TenantStatus { ACTIVE, SUSPENDED, CLOSED }

  public enum IdentityStatus { ACTIVE, DISABLED }

  public enum MembershipStatus { ACTIVE, SUSPENDED, REVOKED }

  public enum IdentitySyncStatus { QUEUED, RUNNING, SUCCEEDED, FAILED, CANCELLED }

  public record Tenant(
      UUID id, UUID tenantId, String name, TenantStatus status, long settingsVersion,
      Instant createdAt, Instant updatedAt) {
  }

  public record User(
      UUID id, UUID tenantId, String issuer, String externalSubject, String displayName,
      String email, IdentityStatus status, Instant createdAt, Instant updatedAt) {
  }

  public record TenantMembership(
      UUID id, UUID tenantId, UUID userId, List<UUID> roleIds, MembershipStatus status,
      long version, Instant createdAt, Instant updatedAt) {
  }

  public record TenantMembershipRole(
      UUID id, UUID tenantId, UUID membershipId, UUID roleId, Instant createdAt) {
  }

  public record Role(
      UUID id, UUID tenantId, String name, List<String> permissionSet, IdentityStatus status,
      long version, Instant createdAt, Instant updatedAt) {
  }

  public record GroupRoleMapping(
      UUID id, UUID tenantId, String groupId, UUID roleId, String objectScope,
      IdentityStatus status, long version, Instant createdAt, Instant updatedAt) {
  }

  public record IdentitySource(
      UUID id, UUID tenantId, String name, String sourceType, IdentityStatus status,
      Map<String, Object> nonSecretConfig, String secretRef, long version,
      Instant lastSyncedAt, Instant createdAt, Instant updatedAt) {
  }

  public record IdentityGroup(
      UUID id, UUID tenantId, UUID identitySourceId, String externalGroupId,
      String name, IdentityStatus status, Instant lastSyncedAt, Instant createdAt, Instant updatedAt) {
  }

  public record IdentitySync(
      UUID id, UUID tenantId, UUID identitySourceId, IdentitySyncStatus status,
      Map<String, Object> differenceSummary, String failureSummary,
      Instant createdAt, Instant updatedAt, Instant completedAt) {
  }

  public record UserPreference(
      UUID id, UUID tenantId, UUID userId, String timezone, String locale,
      Map<String, Object> notificationPolicy, long version, Instant createdAt, Instant updatedAt) {
  }
}
