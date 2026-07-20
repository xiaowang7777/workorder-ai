CREATE TABLE config_versions (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(), tenant_id uuid NOT NULL,
  type varchar(100) NOT NULL, name varchar(200) NOT NULL,
  version_number bigint NOT NULL CHECK (version_number > 0), status varchar(32) NOT NULL,
  non_secret_config jsonb NOT NULL DEFAULT '{}'::jsonb, secret_ref varchar(1000),
  content_hash varchar(128) NOT NULL, created_at timestamptz NOT NULL DEFAULT now(),
  activated_at timestamptz, retired_at timestamptz,
  CONSTRAINT fk_config_versions_tenant FOREIGN KEY (tenant_id) REFERENCES tenants (id),
  CONSTRAINT ck_config_versions_status CHECK (status IN ('DRAFT','TESTING','READY','ACTIVE','RETIRED')),
  CONSTRAINT uq_config_versions_number UNIQUE (tenant_id, type, name, version_number),
  CONSTRAINT uq_config_versions_hash UNIQUE (tenant_id, type, name, content_hash),
  CONSTRAINT uq_config_versions_scope UNIQUE (tenant_id, id)
);

CREATE TABLE prompt_versions (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(), tenant_id uuid NOT NULL,
  name varchar(200) NOT NULL, version_number bigint NOT NULL CHECK (version_number > 0),
  schema_version varchar(100) NOT NULL, content_ref varchar(1000) NOT NULL,
  content_hash varchar(128) NOT NULL, status varchar(32) NOT NULL,
  created_at timestamptz NOT NULL DEFAULT now(), active_at timestamptz, retired_at timestamptz,
  CONSTRAINT fk_prompt_versions_tenant FOREIGN KEY (tenant_id) REFERENCES tenants (id),
  CONSTRAINT ck_prompt_versions_status CHECK (status IN ('DRAFT','TESTING','READY','ACTIVE','RETIRED')),
  CONSTRAINT uq_prompt_versions_number UNIQUE (tenant_id, name, version_number),
  CONSTRAINT uq_prompt_versions_hash UNIQUE (tenant_id, name, content_hash),
  CONSTRAINT uq_prompt_versions_scope UNIQUE (tenant_id, id)
);

CREATE TABLE prompt_tests (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(), tenant_id uuid NOT NULL,
  prompt_version_id uuid NOT NULL, content_hash varchar(128) NOT NULL,
  evaluation_policy_version varchar(100) NOT NULL, status varchar(32) NOT NULL,
  metrics jsonb NOT NULL DEFAULT '{}'::jsonb, failure_summary text,
  created_at timestamptz NOT NULL DEFAULT now(), completed_at timestamptz,
  CONSTRAINT fk_prompt_tests_version FOREIGN KEY (tenant_id, prompt_version_id)
    REFERENCES prompt_versions (tenant_id, id),
  CONSTRAINT ck_prompt_tests_status CHECK (status IN ('QUEUED','RUNNING','SUCCEEDED','FAILED','CANCELLED')),
  CONSTRAINT uq_prompt_tests_scope UNIQUE (tenant_id, id)
);

-- 审计事件没有更新和删除字段，并串联前一完整性哈希，避免普通资源生命周期改写审计事实。
CREATE TABLE audit_events (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(), tenant_id uuid NOT NULL,
  actor_id uuid, actor_type varchar(50) NOT NULL, actor_display_name varchar(200),
  action varchar(200) NOT NULL, object_type varchar(100) NOT NULL, object_id uuid NOT NULL,
  result varchar(100) NOT NULL, changes jsonb NOT NULL DEFAULT '{}'::jsonb,
  occurred_at timestamptz NOT NULL DEFAULT now(), trace_id varchar(200) NOT NULL,
  integrity_hash varchar(128) NOT NULL, previous_integrity_hash varchar(128),
  CONSTRAINT fk_audit_events_tenant FOREIGN KEY (tenant_id) REFERENCES tenants (id),
  CONSTRAINT uq_audit_events_integrity UNIQUE (tenant_id, integrity_hash),
  CONSTRAINT uq_audit_events_scope UNIQUE (tenant_id, id)
);

CREATE TABLE outbox_events (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(), tenant_id uuid NOT NULL,
  aggregate_type varchar(100) NOT NULL, aggregate_id uuid NOT NULL,
  event_type varchar(200) NOT NULL, schema_version varchar(100) NOT NULL,
  payload_ref varchar(1000) NOT NULL, status varchar(32) NOT NULL,
  attempts integer NOT NULL DEFAULT 0 CHECK (attempts >= 0), next_attempt_at timestamptz,
  created_at timestamptz NOT NULL DEFAULT now(), published_at timestamptz,
  CONSTRAINT fk_outbox_events_tenant FOREIGN KEY (tenant_id) REFERENCES tenants (id),
  CONSTRAINT ck_outbox_events_status CHECK (status IN ('PENDING','PUBLISHING','PUBLISHED','FAILED','DEAD')),
  CONSTRAINT uq_outbox_events_scope UNIQUE (tenant_id, id)
);

CREATE TABLE operations (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(), tenant_id uuid NOT NULL,
  type varchar(100) NOT NULL, object_type varchar(100) NOT NULL, object_id uuid NOT NULL,
  status varchar(32) NOT NULL, phase varchar(100) NOT NULL,
  progress_evidence jsonb NOT NULL DEFAULT '{}'::jsonb, result_ref varchar(1000),
  error_code varchar(100), error_summary text, error_retryable boolean,
  started_at timestamptz, completed_at timestamptz,
  created_at timestamptz NOT NULL DEFAULT now(), updated_at timestamptz NOT NULL DEFAULT now(),
  CONSTRAINT fk_operations_tenant FOREIGN KEY (tenant_id) REFERENCES tenants (id),
  CONSTRAINT ck_operations_status CHECK (status IN (
    'QUEUED','RUNNING','WAITING_INPUT','WAITING_APPROVAL','SUCCEEDED','FAILED','CANCELLED')),
  CONSTRAINT uq_operations_scope UNIQUE (tenant_id, id)
);

CREATE TABLE search_queries (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(), tenant_id uuid NOT NULL,
  actor_id uuid NOT NULL, types jsonb NOT NULL DEFAULT '[]'::jsonb,
  query_hash varchar(128) NOT NULL, filters jsonb NOT NULL DEFAULT '{}'::jsonb,
  result_refs jsonb NOT NULL DEFAULT '[]'::jsonb,
  created_at timestamptz NOT NULL DEFAULT now(), expires_at timestamptz NOT NULL,
  CONSTRAINT fk_search_queries_tenant FOREIGN KEY (tenant_id) REFERENCES tenants (id),
  CONSTRAINT uq_search_queries_scope UNIQUE (tenant_id, id)
);

CREATE TABLE notifications (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(), tenant_id uuid NOT NULL,
  recipient_id uuid NOT NULL, type varchar(100) NOT NULL,
  object_type varchar(100) NOT NULL, object_id uuid NOT NULL,
  severity varchar(32) NOT NULL, read_at timestamptz,
  email_delivery_state varchar(32) NOT NULL, template_version varchar(100) NOT NULL,
  deduplication_key varchar(500) NOT NULL, created_at timestamptz NOT NULL DEFAULT now(),
  CONSTRAINT fk_notifications_tenant FOREIGN KEY (tenant_id) REFERENCES tenants (id),
  CONSTRAINT fk_notifications_recipient FOREIGN KEY (tenant_id, recipient_id)
    REFERENCES app_users (tenant_id, id),
  CONSTRAINT ck_notifications_severity CHECK (severity IN ('INFO','WARNING','ERROR','CRITICAL')),
  CONSTRAINT ck_notifications_email CHECK (email_delivery_state IN ('NOT_REQUESTED','PENDING','SENT','FAILED','SUPPRESSED')),
  CONSTRAINT uq_notifications_deduplication UNIQUE (tenant_id, recipient_id, deduplication_key),
  CONSTRAINT uq_notifications_scope UNIQUE (tenant_id, id)
);

CREATE TABLE exports (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(), tenant_id uuid NOT NULL,
  export_type varchar(100) NOT NULL, scope jsonb NOT NULL DEFAULT '{}'::jsonb,
  fields jsonb NOT NULL DEFAULT '[]'::jsonb, purpose text NOT NULL,
  timezone varchar(100) NOT NULL, watermark_policy varchar(200) NOT NULL,
  status varchar(32) NOT NULL, object_ref varchar(1000), expires_at timestamptz NOT NULL,
  created_at timestamptz NOT NULL DEFAULT now(), updated_at timestamptz NOT NULL DEFAULT now(),
  CONSTRAINT fk_exports_tenant FOREIGN KEY (tenant_id) REFERENCES tenants (id),
  CONSTRAINT ck_exports_status CHECK (status IN ('QUEUED','RUNNING','READY','EXPIRED','FAILED','CANCELLED')),
  CONSTRAINT uq_exports_scope UNIQUE (tenant_id, id)
);

ALTER TABLE agent_runs ADD CONSTRAINT fk_agent_runs_prompt_version
  FOREIGN KEY (tenant_id, prompt_version_id) REFERENCES prompt_versions (tenant_id, id);

CREATE UNIQUE INDEX uq_config_versions_active ON config_versions (tenant_id, type, name) WHERE status = 'ACTIVE';
CREATE UNIQUE INDEX uq_prompt_versions_active ON prompt_versions (tenant_id, name) WHERE status = 'ACTIVE';
CREATE INDEX ix_audit_events_time ON audit_events (tenant_id, occurred_at DESC, id);
CREATE INDEX ix_audit_events_object ON audit_events (tenant_id, object_type, object_id, occurred_at DESC);
CREATE INDEX ix_audit_events_trace ON audit_events (tenant_id, trace_id);
CREATE INDEX ix_outbox_events_worker ON outbox_events (status, next_attempt_at, created_at);
CREATE INDEX ix_operations_status ON operations (tenant_id, status, updated_at DESC);
CREATE INDEX ix_search_queries_expiry ON search_queries (tenant_id, expires_at);
CREATE INDEX ix_notifications_recipient ON notifications (tenant_id, recipient_id, read_at, created_at DESC);
CREATE INDEX ix_exports_expiry ON exports (tenant_id, status, expires_at);
