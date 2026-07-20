package com.example.workorder.knowledge.domain;

import com.example.workorder.common.domain.DomainTypes.Failure;
import com.example.workorder.common.domain.DomainTypes.PageRange;

import java.time.Instant;
import java.util.List;
import java.util.Map;
import java.util.UUID;

/**
 * 文档、解析产物和索引版本分别建模，保证切换 Embedding 时可以复用解析结果且不改写历史引用。
 */
public final class KnowledgeModels {

  private KnowledgeModels() {
  }

  public enum KnowledgeBaseStatus { ACTIVE, DISABLED, DELETING }

  public enum KnowledgeBaseVersionStatus { DRAFT, BUILDING, VALIDATING, READY, ACTIVE, FAILED, RETIRED }

  public enum DocumentVersionStatus { RECEIVED, PROCESSING, READY, FAILED, DISABLED, RETIRED }

  public enum DocumentQualityReviewStatus { NOT_REQUIRED, NEEDS_REVIEW, APPROVED, REJECTED }

  public enum IndexCompatibilityStatus { OK, REBUILD_REQUIRED }

  public enum ProcessingRunStatus {
    QUEUED, SCANNING, PARSING, CHUNKING, EMBEDDING, INDEXING, VALIDATING,
    SUCCEEDED, FAILED, CANCELLED
  }

  public enum IndexVersionStatus { BUILDING, VALIDATING, READY, ACTIVE, FAILED, RETIRED }

  public record KnowledgeBase(
      UUID id, UUID tenantId, String name, String normalizedName, String description, KnowledgeBaseStatus status,
      Map<String, Object> accessPolicy, UUID activeVersionId, long version,
      Instant createdAt, Instant updatedAt, Instant deletedAt) {
  }

  public record KnowledgeBaseVersion(
      UUID id, UUID tenantId, UUID knowledgeBaseId, long versionNumber,
      KnowledgeBaseVersionStatus status, String documentSetHash, List<UUID> profileIds,
      UUID indexVersionId, Instant createdAt, Instant publishedAt) {
  }

  /**
   * 快照关系保存顺序和内容哈希，避免只依赖“当前文档版本”导致历史知识集合不可重建。
   */
  public record KnowledgeBaseDocumentVersion(
      UUID id, UUID tenantId, UUID knowledgeBaseVersionId, UUID documentVersionId,
      int ordinal, String contentHash, Instant addedAt) {
  }

  public record KnowledgeBaseVersionProfile(
      UUID id, UUID tenantId, UUID knowledgeBaseVersionId, String profileType,
      UUID chatModelProfileId, UUID embeddingProfileId, UUID parserProfileId,
      int ordinal, String configHash, Instant addedAt) {
  }

  public record KnowledgeDocument(
      UUID id, UUID tenantId, UUID knowledgeBaseId, String name, UUID currentVersionId,
      boolean enabled, long version, Instant createdAt, Instant updatedAt, Instant deletedAt) {
  }

  public record DocumentVersion(
      UUID id, UUID tenantId, UUID documentId, long versionNumber, String storageObjectId,
      String contentHash, UUID parserProfileId, DocumentVersionStatus status,
      DocumentQualityReviewStatus qualityReviewStatus,
      IndexCompatibilityStatus indexCompatibilityStatus, Integer pageCount,
      Instant createdAt, Instant updatedAt) {
  }

  public record ParsedArtifact(
      UUID id, UUID tenantId, UUID documentVersionId, String parserProfileVersion,
      String adapterVersion, String optionsHash, String contentHash, String artifactRef,
      Map<String, Object> quality, Instant createdAt) {
  }

  public record ParsedPage(
      UUID id, UUID tenantId, UUID parsedArtifactId, UUID documentVersionId, int pageNumber,
      String textRef, String tableSummary, Map<String, Object> quality, Instant createdAt) {
  }

  public record DocumentChunk(
      UUID id, UUID tenantId, UUID documentVersionId, int ordinal, String content,
      String contentHash, PageRange pageRange, List<String> headingPath, int tokenCount,
      Map<String, Object> metadata, Instant createdAt) {
  }

  public record DocumentQualityReview(
      UUID id, UUID tenantId, UUID documentVersionId, String decision,
      String comment, List<Integer> sampledPages, UUID reviewerId, Instant createdAt) {
  }

  public record ProcessingRun(
      UUID id, UUID tenantId, UUID documentVersionId, ProcessingRunStatus status,
      String phase, int attempt, Failure failure, Instant nextAttemptAt,
      Instant createdAt, Instant updatedAt, Instant completedAt) {
  }

  public record EmbeddingIndexVersion(
      UUID id, UUID tenantId, UUID knowledgeBaseVersionId, UUID profileId, int dimensions,
      String compatibilityKey, IndexVersionStatus status, Instant builtAt,
      Instant activatedAt, Instant retiredAt) {
  }

  /**
   * 向量携带索引版本和兼容键，确保检索在召回前即可拒绝混用不同向量空间。
   */
  public record EmbeddingVector(
      UUID id, UUID tenantId, UUID indexVersionId, UUID chunkId, int dimensions,
      String compatibilityKey, List<Float> values, Instant createdAt) {
  }
}
