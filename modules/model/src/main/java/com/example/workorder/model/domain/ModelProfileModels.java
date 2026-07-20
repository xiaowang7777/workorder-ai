package com.example.workorder.model.domain;

import com.example.workorder.common.domain.DomainTypes.Failure;

import java.time.Instant;
import java.util.Map;
import java.util.UUID;

/**
 * Profile 只保存非敏感配置和 Secret 引用，使 Provider 切换不会把凭证带入领域模型或历史快照。
 */
public final class ModelProfileModels {

  private ModelProfileModels() {
  }

  public enum ProfileStatus { DRAFT, VALIDATING, READY, ACTIVE, DEGRADED, DISABLED, RETIRED }

  public enum ProfileTestStatus { QUEUED, RUNNING, SUCCEEDED, FAILED, CANCELLED }

  public record ChatModelProfile(
      UUID id, UUID tenantId, String name, String provider, String model, String baseUrl,
      Map<String, Object> capabilities, Map<String, Object> nonSecretConfig, String secretRef,
      ProfileStatus status, long configVersion, Instant createdAt, Instant updatedAt) {
  }

  public record EmbeddingProfile(
      UUID id, UUID tenantId, String name, String provider, String model, String baseUrl,
      int dimensions, String metric, String normalization, String compatibilityKey,
      Map<String, Object> nonSecretConfig, String secretRef, ProfileStatus status,
      long configVersion, Instant createdAt, Instant updatedAt) {
  }

  public record ParserProfile(
      UUID id, UUID tenantId, String name, String provider, String adapterVersion,
      Map<String, Object> options, String secretRef, ProfileStatus status,
      long configVersion, Instant createdAt, Instant updatedAt) {
  }

  public record ProfileTest(
      UUID id, UUID tenantId, String profileType, UUID chatModelProfileId,
      UUID embeddingProfileId, UUID parserProfileId, long configVersion,
      ProfileTestStatus status, Map<String, Object> capabilityResult, Long latencyMillis,
      Failure failure, Instant createdAt, Instant completedAt) {
  }
}
