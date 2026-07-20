CREATE EXTENSION IF NOT EXISTS vector;

CREATE TABLE chat_model_profiles (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(), tenant_id uuid NOT NULL,
  name varchar(200) NOT NULL, provider varchar(100) NOT NULL, model varchar(300) NOT NULL,
  base_url varchar(1000), capabilities jsonb NOT NULL DEFAULT '{}'::jsonb,
  non_secret_config jsonb NOT NULL DEFAULT '{}'::jsonb, secret_ref varchar(1000),
  status varchar(32) NOT NULL, config_version bigint NOT NULL DEFAULT 0 CHECK (config_version >= 0),
  created_at timestamptz NOT NULL DEFAULT now(), updated_at timestamptz NOT NULL DEFAULT now(),
  CONSTRAINT fk_chat_profiles_tenant FOREIGN KEY (tenant_id) REFERENCES tenants (id),
  CONSTRAINT ck_chat_profiles_status CHECK (status IN ('DRAFT','VALIDATING','READY','ACTIVE','DEGRADED','DISABLED','RETIRED')),
  CONSTRAINT uq_chat_profiles_name_version UNIQUE (tenant_id, name, config_version),
  CONSTRAINT uq_chat_profiles_scope UNIQUE (tenant_id, id)
);

CREATE TABLE embedding_profiles (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(), tenant_id uuid NOT NULL,
  name varchar(200) NOT NULL, provider varchar(100) NOT NULL, model varchar(300) NOT NULL,
  base_url varchar(1000), dimensions integer NOT NULL CHECK (dimensions > 0),
  metric varchar(32) NOT NULL, normalization varchar(32) NOT NULL,
  compatibility_key varchar(500) NOT NULL, non_secret_config jsonb NOT NULL DEFAULT '{}'::jsonb,
  secret_ref varchar(1000), status varchar(32) NOT NULL,
  config_version bigint NOT NULL DEFAULT 0 CHECK (config_version >= 0),
  created_at timestamptz NOT NULL DEFAULT now(), updated_at timestamptz NOT NULL DEFAULT now(),
  CONSTRAINT fk_embedding_profiles_tenant FOREIGN KEY (tenant_id) REFERENCES tenants (id),
  CONSTRAINT ck_embedding_profiles_status CHECK (status IN ('DRAFT','VALIDATING','READY','ACTIVE','DEGRADED','DISABLED','RETIRED')),
  CONSTRAINT uq_embedding_profiles_name_version UNIQUE (tenant_id, name, config_version),
  CONSTRAINT uq_embedding_profiles_scope UNIQUE (tenant_id, id)
);

CREATE TABLE parser_profiles (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(), tenant_id uuid NOT NULL,
  name varchar(200) NOT NULL, provider varchar(100) NOT NULL, adapter_version varchar(100) NOT NULL,
  options jsonb NOT NULL DEFAULT '{}'::jsonb, secret_ref varchar(1000), status varchar(32) NOT NULL,
  config_version bigint NOT NULL DEFAULT 0 CHECK (config_version >= 0),
  created_at timestamptz NOT NULL DEFAULT now(), updated_at timestamptz NOT NULL DEFAULT now(),
  CONSTRAINT fk_parser_profiles_tenant FOREIGN KEY (tenant_id) REFERENCES tenants (id),
  CONSTRAINT ck_parser_profiles_status CHECK (status IN ('DRAFT','VALIDATING','READY','ACTIVE','DEGRADED','DISABLED','RETIRED')),
  CONSTRAINT uq_parser_profiles_name_version UNIQUE (tenant_id, name, config_version),
  CONSTRAINT uq_parser_profiles_scope UNIQUE (tenant_id, id)
);

CREATE TABLE profile_tests (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(), tenant_id uuid NOT NULL,
  profile_type varchar(32) NOT NULL, chat_model_profile_id uuid,
  embedding_profile_id uuid, parser_profile_id uuid,
  config_version bigint NOT NULL CHECK (config_version >= 0), status varchar(32) NOT NULL,
  capability_result jsonb NOT NULL DEFAULT '{}'::jsonb, latency_millis bigint,
  failure_code varchar(100), failure_summary text, failure_retryable boolean,
  created_at timestamptz NOT NULL DEFAULT now(), completed_at timestamptz,
  CONSTRAINT fk_profile_tests_tenant FOREIGN KEY (tenant_id) REFERENCES tenants (id),
  CONSTRAINT fk_profile_tests_chat FOREIGN KEY (tenant_id, chat_model_profile_id)
    REFERENCES chat_model_profiles (tenant_id, id),
  CONSTRAINT fk_profile_tests_embedding FOREIGN KEY (tenant_id, embedding_profile_id)
    REFERENCES embedding_profiles (tenant_id, id),
  CONSTRAINT fk_profile_tests_parser FOREIGN KEY (tenant_id, parser_profile_id)
    REFERENCES parser_profiles (tenant_id, id),
  CONSTRAINT ck_profile_tests_type CHECK (profile_type IN ('CHAT_MODEL','EMBEDDING','PARSER')),
  CONSTRAINT ck_profile_tests_single_target CHECK (
    num_nonnulls(chat_model_profile_id, embedding_profile_id, parser_profile_id) = 1
    AND (profile_type <> 'CHAT_MODEL' OR chat_model_profile_id IS NOT NULL)
    AND (profile_type <> 'EMBEDDING' OR embedding_profile_id IS NOT NULL)
    AND (profile_type <> 'PARSER' OR parser_profile_id IS NOT NULL)),
  CONSTRAINT ck_profile_tests_status CHECK (status IN ('QUEUED','RUNNING','SUCCEEDED','FAILED','CANCELLED')),
  CONSTRAINT uq_profile_tests_scope UNIQUE (tenant_id, id)
);

CREATE UNIQUE INDEX uq_chat_profiles_active_name ON chat_model_profiles (tenant_id, name) WHERE status = 'ACTIVE';
CREATE UNIQUE INDEX uq_embedding_profiles_active_name ON embedding_profiles (tenant_id, name) WHERE status = 'ACTIVE';
CREATE UNIQUE INDEX uq_parser_profiles_active_name ON parser_profiles (tenant_id, name) WHERE status = 'ACTIVE';

CREATE TABLE knowledge_bases (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(), tenant_id uuid NOT NULL,
  name varchar(300) NOT NULL, normalized_name varchar(300) NOT NULL, description text,
  status varchar(32) NOT NULL,
  access_policy jsonb NOT NULL DEFAULT '{}'::jsonb, active_version_id uuid,
  version bigint NOT NULL DEFAULT 0 CHECK (version >= 0),
  created_at timestamptz NOT NULL DEFAULT now(), updated_at timestamptz NOT NULL DEFAULT now(),
  deleted_at timestamptz,
  CONSTRAINT fk_knowledge_bases_tenant FOREIGN KEY (tenant_id) REFERENCES tenants (id),
  CONSTRAINT ck_knowledge_bases_status CHECK (status IN ('ACTIVE','DISABLED','DELETING')),
  CONSTRAINT uq_knowledge_bases_name UNIQUE (tenant_id, normalized_name),
  CONSTRAINT uq_knowledge_bases_scope UNIQUE (tenant_id, id)
);

CREATE TABLE knowledge_base_versions (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(), tenant_id uuid NOT NULL,
  knowledge_base_id uuid NOT NULL, version_number bigint NOT NULL CHECK (version_number > 0),
  status varchar(32) NOT NULL, document_set_hash varchar(128) NOT NULL,
  index_version_id uuid,
  created_at timestamptz NOT NULL DEFAULT now(), published_at timestamptz,
  CONSTRAINT fk_kb_versions_base FOREIGN KEY (tenant_id, knowledge_base_id)
    REFERENCES knowledge_bases (tenant_id, id),
  CONSTRAINT ck_kb_versions_status CHECK (status IN ('DRAFT','BUILDING','VALIDATING','READY','ACTIVE','FAILED','RETIRED')),
  CONSTRAINT uq_kb_versions_number UNIQUE (tenant_id, knowledge_base_id, version_number),
  CONSTRAINT uq_kb_versions_scope UNIQUE (tenant_id, id),
  CONSTRAINT uq_kb_versions_owner UNIQUE (tenant_id, id, knowledge_base_id)
);

CREATE TABLE knowledge_documents (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(), tenant_id uuid NOT NULL,
  knowledge_base_id uuid NOT NULL, name varchar(500) NOT NULL, current_version_id uuid,
  enabled boolean NOT NULL DEFAULT true, version bigint NOT NULL DEFAULT 0 CHECK (version >= 0),
  created_at timestamptz NOT NULL DEFAULT now(), updated_at timestamptz NOT NULL DEFAULT now(),
  deleted_at timestamptz,
  CONSTRAINT fk_documents_base FOREIGN KEY (tenant_id, knowledge_base_id)
    REFERENCES knowledge_bases (tenant_id, id),
  CONSTRAINT uq_documents_scope UNIQUE (tenant_id, id)
);

CREATE TABLE document_versions (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(), tenant_id uuid NOT NULL,
  document_id uuid NOT NULL, version_number bigint NOT NULL CHECK (version_number > 0),
  storage_object_id varchar(1000) NOT NULL, content_hash varchar(128) NOT NULL,
  parser_profile_id uuid NOT NULL, status varchar(32) NOT NULL,
  quality_review_status varchar(32) NOT NULL, index_compatibility_status varchar(32) NOT NULL,
  page_count integer CHECK (page_count IS NULL OR page_count >= 0),
  created_at timestamptz NOT NULL DEFAULT now(), updated_at timestamptz NOT NULL DEFAULT now(),
  CONSTRAINT fk_document_versions_document FOREIGN KEY (tenant_id, document_id)
    REFERENCES knowledge_documents (tenant_id, id),
  CONSTRAINT fk_document_versions_parser FOREIGN KEY (tenant_id, parser_profile_id)
    REFERENCES parser_profiles (tenant_id, id),
  CONSTRAINT ck_document_versions_status CHECK (status IN ('RECEIVED','PROCESSING','READY','FAILED','DISABLED','RETIRED')),
  CONSTRAINT ck_document_versions_quality CHECK (quality_review_status IN ('NOT_REQUIRED','NEEDS_REVIEW','APPROVED','REJECTED')),
  CONSTRAINT ck_document_versions_compatibility CHECK (index_compatibility_status IN ('OK','REBUILD_REQUIRED')),
  CONSTRAINT uq_document_versions_number UNIQUE (tenant_id, document_id, version_number),
  CONSTRAINT uq_document_versions_scope UNIQUE (tenant_id, id),
  CONSTRAINT uq_document_versions_owner UNIQUE (tenant_id, id, document_id)
);

CREATE TABLE knowledge_base_document_versions (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(), tenant_id uuid NOT NULL,
  knowledge_base_version_id uuid NOT NULL, document_version_id uuid NOT NULL,
  ordinal integer NOT NULL CHECK (ordinal >= 0), content_hash varchar(128) NOT NULL,
  added_at timestamptz NOT NULL DEFAULT now(),
  CONSTRAINT fk_kb_document_versions_base FOREIGN KEY (tenant_id, knowledge_base_version_id)
    REFERENCES knowledge_base_versions (tenant_id, id),
  CONSTRAINT fk_kb_document_versions_document FOREIGN KEY (tenant_id, document_version_id)
    REFERENCES document_versions (tenant_id, id),
  CONSTRAINT uq_kb_document_versions_member UNIQUE (tenant_id, knowledge_base_version_id, document_version_id),
  CONSTRAINT uq_kb_document_versions_ordinal UNIQUE (tenant_id, knowledge_base_version_id, ordinal),
  CONSTRAINT uq_kb_document_versions_scope UNIQUE (tenant_id, id)
);

-- Profile 成员显式持久化类型、顺序和配置哈希，避免数组引用绕过租户与版本一致性校验。
CREATE TABLE knowledge_base_version_profiles (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(), tenant_id uuid NOT NULL,
  knowledge_base_version_id uuid NOT NULL, profile_type varchar(32) NOT NULL,
  chat_model_profile_id uuid, embedding_profile_id uuid, parser_profile_id uuid,
  ordinal integer NOT NULL CHECK (ordinal >= 0),
  config_hash varchar(128) NOT NULL, added_at timestamptz NOT NULL DEFAULT now(),
  CONSTRAINT fk_kb_version_profiles_base FOREIGN KEY (tenant_id, knowledge_base_version_id)
    REFERENCES knowledge_base_versions (tenant_id, id),
  CONSTRAINT fk_kb_version_profiles_chat FOREIGN KEY (tenant_id, chat_model_profile_id)
    REFERENCES chat_model_profiles (tenant_id, id),
  CONSTRAINT fk_kb_version_profiles_embedding FOREIGN KEY (tenant_id, embedding_profile_id)
    REFERENCES embedding_profiles (tenant_id, id),
  CONSTRAINT fk_kb_version_profiles_parser FOREIGN KEY (tenant_id, parser_profile_id)
    REFERENCES parser_profiles (tenant_id, id),
  CONSTRAINT ck_kb_version_profiles_type CHECK (profile_type IN ('CHAT_MODEL','EMBEDDING','PARSER')),
  CONSTRAINT ck_kb_version_profiles_single_target CHECK (
    num_nonnulls(chat_model_profile_id, embedding_profile_id, parser_profile_id) = 1
    AND (profile_type <> 'CHAT_MODEL' OR chat_model_profile_id IS NOT NULL)
    AND (profile_type <> 'EMBEDDING' OR embedding_profile_id IS NOT NULL)
    AND (profile_type <> 'PARSER' OR parser_profile_id IS NOT NULL)),
  CONSTRAINT uq_kb_version_profiles_ordinal UNIQUE (tenant_id, knowledge_base_version_id, profile_type, ordinal),
  CONSTRAINT uq_kb_version_profiles_scope UNIQUE (tenant_id, id)
);

CREATE UNIQUE INDEX uq_kb_version_profiles_chat
  ON knowledge_base_version_profiles (tenant_id, knowledge_base_version_id, chat_model_profile_id)
  WHERE chat_model_profile_id IS NOT NULL;
CREATE UNIQUE INDEX uq_kb_version_profiles_embedding
  ON knowledge_base_version_profiles (tenant_id, knowledge_base_version_id, embedding_profile_id)
  WHERE embedding_profile_id IS NOT NULL;
CREATE UNIQUE INDEX uq_kb_version_profiles_parser
  ON knowledge_base_version_profiles (tenant_id, knowledge_base_version_id, parser_profile_id)
  WHERE parser_profile_id IS NOT NULL;

CREATE TABLE parsed_artifacts (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(), tenant_id uuid NOT NULL,
  document_version_id uuid NOT NULL, parser_profile_version varchar(100) NOT NULL,
  adapter_version varchar(100) NOT NULL, options_hash varchar(128) NOT NULL,
  content_hash varchar(128) NOT NULL, artifact_ref varchar(1000) NOT NULL,
  quality jsonb NOT NULL DEFAULT '{}'::jsonb, created_at timestamptz NOT NULL DEFAULT now(),
  CONSTRAINT fk_parsed_artifacts_document FOREIGN KEY (tenant_id, document_version_id)
    REFERENCES document_versions (tenant_id, id),
  CONSTRAINT uq_parsed_artifacts_cache UNIQUE (
    tenant_id, content_hash, parser_profile_version, adapter_version, options_hash),
  CONSTRAINT uq_parsed_artifacts_scope UNIQUE (tenant_id, id)
);

CREATE TABLE parsed_pages (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(), tenant_id uuid NOT NULL,
  parsed_artifact_id uuid NOT NULL, document_version_id uuid NOT NULL,
  page_number integer NOT NULL CHECK (page_number > 0), text_ref varchar(1000) NOT NULL,
  table_summary text, quality jsonb NOT NULL DEFAULT '{}'::jsonb,
  created_at timestamptz NOT NULL DEFAULT now(),
  CONSTRAINT fk_parsed_pages_artifact FOREIGN KEY (tenant_id, parsed_artifact_id)
    REFERENCES parsed_artifacts (tenant_id, id),
  CONSTRAINT fk_parsed_pages_document FOREIGN KEY (tenant_id, document_version_id)
    REFERENCES document_versions (tenant_id, id),
  CONSTRAINT uq_parsed_pages_number UNIQUE (tenant_id, document_version_id, page_number),
  CONSTRAINT uq_parsed_pages_scope UNIQUE (tenant_id, id)
);

CREATE TABLE document_chunks (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(), tenant_id uuid NOT NULL,
  document_version_id uuid NOT NULL, ordinal integer NOT NULL CHECK (ordinal >= 0),
  content text NOT NULL, content_hash varchar(128) NOT NULL,
  start_page integer NOT NULL CHECK (start_page > 0), end_page integer NOT NULL CHECK (end_page >= start_page),
  heading_path jsonb NOT NULL DEFAULT '[]'::jsonb, token_count integer NOT NULL CHECK (token_count >= 0),
  metadata jsonb NOT NULL DEFAULT '{}'::jsonb, created_at timestamptz NOT NULL DEFAULT now(),
  CONSTRAINT fk_document_chunks_version FOREIGN KEY (tenant_id, document_version_id)
    REFERENCES document_versions (tenant_id, id),
  CONSTRAINT uq_document_chunks_ordinal UNIQUE (tenant_id, document_version_id, ordinal),
  CONSTRAINT uq_document_chunks_scope UNIQUE (tenant_id, id),
  CONSTRAINT uq_document_chunks_owner UNIQUE (tenant_id, id, document_version_id)
);

CREATE TABLE processing_runs (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(), tenant_id uuid NOT NULL,
  document_version_id uuid NOT NULL, status varchar(32) NOT NULL, phase varchar(100) NOT NULL,
  attempt integer NOT NULL DEFAULT 0 CHECK (attempt >= 0), failure_code varchar(100),
  failure_summary text, failure_retryable boolean, next_attempt_at timestamptz,
  created_at timestamptz NOT NULL DEFAULT now(), updated_at timestamptz NOT NULL DEFAULT now(),
  completed_at timestamptz,
  CONSTRAINT fk_processing_runs_document FOREIGN KEY (tenant_id, document_version_id)
    REFERENCES document_versions (tenant_id, id),
  CONSTRAINT ck_processing_runs_status CHECK (status IN (
    'QUEUED','SCANNING','PARSING','CHUNKING','EMBEDDING','INDEXING','VALIDATING','SUCCEEDED','FAILED','CANCELLED')),
  CONSTRAINT uq_processing_runs_scope UNIQUE (tenant_id, id)
);

CREATE TABLE document_quality_reviews (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(), tenant_id uuid NOT NULL,
  document_version_id uuid NOT NULL, decision varchar(32) NOT NULL,
  comment text, sampled_pages integer[] NOT NULL DEFAULT ARRAY[]::integer[],
  reviewer_id uuid NOT NULL, created_at timestamptz NOT NULL DEFAULT now(),
  CONSTRAINT fk_quality_reviews_document FOREIGN KEY (tenant_id, document_version_id)
    REFERENCES document_versions (tenant_id, id),
  CONSTRAINT ck_quality_reviews_decision CHECK (decision IN ('APPROVE','REJECT')),
  CONSTRAINT uq_quality_reviews_scope UNIQUE (tenant_id, id)
);

CREATE TABLE embedding_index_versions (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(), tenant_id uuid NOT NULL,
  knowledge_base_version_id uuid NOT NULL, profile_id uuid NOT NULL,
  dimensions integer NOT NULL CHECK (dimensions > 0), compatibility_key varchar(500) NOT NULL,
  status varchar(32) NOT NULL, built_at timestamptz, activated_at timestamptz, retired_at timestamptz,
  CONSTRAINT fk_index_versions_base FOREIGN KEY (tenant_id, knowledge_base_version_id)
    REFERENCES knowledge_base_versions (tenant_id, id),
  CONSTRAINT fk_index_versions_profile FOREIGN KEY (tenant_id, profile_id)
    REFERENCES embedding_profiles (tenant_id, id),
  CONSTRAINT ck_index_versions_status CHECK (status IN ('BUILDING','VALIDATING','READY','ACTIVE','FAILED','RETIRED')),
  CONSTRAINT uq_index_versions_scope UNIQUE (tenant_id, id),
  CONSTRAINT uq_index_versions_owner UNIQUE (tenant_id, id, knowledge_base_version_id),
  CONSTRAINT uq_index_versions_compatibility UNIQUE (tenant_id, id, dimensions, compatibility_key)
);

-- vector 不固定全局维度；每个索引版本有自己的兼容键，ANN 索引由后续索引构建流程按该版本创建。
CREATE TABLE embedding_vectors (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(), tenant_id uuid NOT NULL,
  index_version_id uuid NOT NULL, chunk_id uuid NOT NULL,
  dimensions integer NOT NULL CHECK (dimensions > 0), compatibility_key varchar(500) NOT NULL,
  embedding vector NOT NULL, created_at timestamptz NOT NULL DEFAULT now(),
  CONSTRAINT fk_embedding_vectors_index FOREIGN KEY (
    tenant_id, index_version_id, dimensions, compatibility_key)
    REFERENCES embedding_index_versions (tenant_id, id, dimensions, compatibility_key),
  CONSTRAINT fk_embedding_vectors_chunk FOREIGN KEY (tenant_id, chunk_id)
    REFERENCES document_chunks (tenant_id, id),
  CONSTRAINT ck_embedding_vectors_dimensions CHECK (vector_dims(embedding) = dimensions),
  CONSTRAINT uq_embedding_vectors_chunk UNIQUE (tenant_id, index_version_id, chunk_id),
  CONSTRAINT uq_embedding_vectors_scope UNIQUE (tenant_id, id)
);

ALTER TABLE knowledge_bases ADD CONSTRAINT fk_knowledge_bases_active_version
  FOREIGN KEY (tenant_id, active_version_id, id)
  REFERENCES knowledge_base_versions (tenant_id, id, knowledge_base_id);
ALTER TABLE knowledge_documents ADD CONSTRAINT fk_documents_current_version
  FOREIGN KEY (tenant_id, current_version_id, id)
  REFERENCES document_versions (tenant_id, id, document_id);
ALTER TABLE knowledge_base_versions ADD CONSTRAINT fk_kb_versions_index
  FOREIGN KEY (tenant_id, index_version_id, id)
  REFERENCES embedding_index_versions (tenant_id, id, knowledge_base_version_id);

CREATE UNIQUE INDEX uq_kb_versions_active ON knowledge_base_versions (tenant_id, knowledge_base_id) WHERE status = 'ACTIVE';
CREATE UNIQUE INDEX uq_index_versions_active ON embedding_index_versions (tenant_id, knowledge_base_version_id) WHERE status = 'ACTIVE';
CREATE INDEX ix_knowledge_bases_status ON knowledge_bases (tenant_id, status, updated_at DESC);
CREATE INDEX ix_document_versions_status ON document_versions (tenant_id, status, updated_at DESC);
CREATE INDEX ix_document_chunks_version ON document_chunks (tenant_id, document_version_id, ordinal);
CREATE INDEX ix_processing_runs_worker ON processing_runs (status, next_attempt_at, created_at);
