CREATE TABLE tool_catalog_snapshots (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(), tenant_id uuid NOT NULL,
  content_hash varchar(128) NOT NULL, created_at timestamptz NOT NULL DEFAULT now(),
  CONSTRAINT fk_tool_catalog_snapshots_tenant FOREIGN KEY (tenant_id) REFERENCES tenants (id),
  CONSTRAINT uq_tool_catalog_snapshots_hash UNIQUE (tenant_id, content_hash),
  CONSTRAINT uq_tool_catalog_snapshots_scope UNIQUE (tenant_id, id)
);

CREATE TABLE tool_catalog_snapshot_members (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(), tenant_id uuid NOT NULL,
  snapshot_id uuid NOT NULL, tool_version_id uuid NOT NULL,
  ordinal integer NOT NULL CHECK (ordinal >= 0), definition_hash varchar(128) NOT NULL,
  added_at timestamptz NOT NULL DEFAULT now(),
  CONSTRAINT fk_tool_catalog_members_snapshot FOREIGN KEY (tenant_id, snapshot_id)
    REFERENCES tool_catalog_snapshots (tenant_id, id),
  CONSTRAINT uq_tool_catalog_members_version UNIQUE (tenant_id, snapshot_id, tool_version_id),
  CONSTRAINT uq_tool_catalog_members_ordinal UNIQUE (tenant_id, snapshot_id, ordinal),
  CONSTRAINT uq_tool_catalog_members_scope UNIQUE (tenant_id, id)
);

CREATE TABLE policy_snapshots (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(), tenant_id uuid NOT NULL,
  content_hash varchar(128) NOT NULL, created_at timestamptz NOT NULL DEFAULT now(),
  CONSTRAINT fk_policy_snapshots_tenant FOREIGN KEY (tenant_id) REFERENCES tenants (id),
  CONSTRAINT uq_policy_snapshots_hash UNIQUE (tenant_id, content_hash),
  CONSTRAINT uq_policy_snapshots_scope UNIQUE (tenant_id, id)
);

CREATE TABLE policy_snapshot_members (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(), tenant_id uuid NOT NULL,
  snapshot_id uuid NOT NULL, policy_version_id uuid NOT NULL,
  ordinal integer NOT NULL CHECK (ordinal >= 0), content_hash varchar(128) NOT NULL,
  added_at timestamptz NOT NULL DEFAULT now(),
  CONSTRAINT fk_policy_members_snapshot FOREIGN KEY (tenant_id, snapshot_id)
    REFERENCES policy_snapshots (tenant_id, id),
  CONSTRAINT uq_policy_members_version UNIQUE (tenant_id, snapshot_id, policy_version_id),
  CONSTRAINT uq_policy_members_ordinal UNIQUE (tenant_id, snapshot_id, ordinal),
  CONSTRAINT uq_policy_members_scope UNIQUE (tenant_id, id)
);

CREATE TABLE agent_runs (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(), tenant_id uuid NOT NULL,
  ticket_id uuid NOT NULL, status varchar(32) NOT NULL, phase varchar(100) NOT NULL,
  trigger_type varchar(100) NOT NULL, prompt_version_id uuid NOT NULL,
  chat_model_profile_id uuid NOT NULL, tool_catalog_snapshot_id uuid NOT NULL,
  policy_snapshot_id uuid NOT NULL, checkpoint_version bigint NOT NULL DEFAULT 0 CHECK (checkpoint_version >= 0),
  usage jsonb NOT NULL DEFAULT '{}'::jsonb, failure_code varchar(100), failure_summary text,
  failure_retryable boolean, next_attempt_at timestamptz,
  created_at timestamptz NOT NULL DEFAULT now(), updated_at timestamptz NOT NULL DEFAULT now(),
  completed_at timestamptz,
  CONSTRAINT fk_agent_runs_ticket FOREIGN KEY (tenant_id, ticket_id) REFERENCES tickets (tenant_id, id),
  CONSTRAINT fk_agent_runs_chat_profile FOREIGN KEY (tenant_id, chat_model_profile_id)
    REFERENCES chat_model_profiles (tenant_id, id),
  CONSTRAINT fk_agent_runs_tool_snapshot FOREIGN KEY (tenant_id, tool_catalog_snapshot_id)
    REFERENCES tool_catalog_snapshots (tenant_id, id),
  CONSTRAINT fk_agent_runs_policy_snapshot FOREIGN KEY (tenant_id, policy_snapshot_id)
    REFERENCES policy_snapshots (tenant_id, id),
  CONSTRAINT ck_agent_runs_status CHECK (status IN (
    'QUEUED','RUNNING','WAITING_INFO','WAITING_APPROVAL','CANCELLING','SUCCEEDED','FAILED','REJECTED','CANCELLED')),
  CONSTRAINT ck_agent_runs_trigger CHECK (trigger_type IN ('USER_REQUEST','STAFF_REQUEST','AUTOMATION','RETRY')),
  CONSTRAINT uq_agent_runs_scope UNIQUE (tenant_id, id)
);

-- Run 与知识版本、索引版本及检索配置成组冻结，恢复时不能替换为“当前活动”配置。
CREATE TABLE agent_knowledge_snapshots (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(), tenant_id uuid NOT NULL,
  agent_run_id uuid NOT NULL, knowledge_base_version_id uuid NOT NULL,
  index_version_id uuid NOT NULL, retrieval_config_hash varchar(128) NOT NULL,
  ordinal integer NOT NULL CHECK (ordinal >= 0), created_at timestamptz NOT NULL DEFAULT now(),
  CONSTRAINT fk_agent_knowledge_run FOREIGN KEY (tenant_id, agent_run_id)
    REFERENCES agent_runs (tenant_id, id),
  CONSTRAINT fk_agent_knowledge_version FOREIGN KEY (tenant_id, knowledge_base_version_id)
    REFERENCES knowledge_base_versions (tenant_id, id),
  CONSTRAINT fk_agent_knowledge_index FOREIGN KEY (
    tenant_id, index_version_id, knowledge_base_version_id)
    REFERENCES embedding_index_versions (tenant_id, id, knowledge_base_version_id),
  CONSTRAINT uq_agent_knowledge_version UNIQUE (tenant_id, agent_run_id, knowledge_base_version_id),
  CONSTRAINT uq_agent_knowledge_ordinal UNIQUE (tenant_id, agent_run_id, ordinal),
  CONSTRAINT uq_agent_knowledge_scope UNIQUE (tenant_id, id)
);

CREATE TABLE action_plan_snapshots (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(), tenant_id uuid NOT NULL,
  agent_run_id uuid NOT NULL, plan_version bigint NOT NULL CHECK (plan_version > 0),
  schema_version varchar(100) NOT NULL, content jsonb NOT NULL, content_hash varchar(128) NOT NULL,
  created_at timestamptz NOT NULL DEFAULT now(),
  CONSTRAINT fk_action_plans_run FOREIGN KEY (tenant_id, agent_run_id) REFERENCES agent_runs (tenant_id, id),
  CONSTRAINT uq_action_plans_version UNIQUE (tenant_id, agent_run_id, plan_version),
  CONSTRAINT uq_action_plans_scope UNIQUE (tenant_id, id)
);

CREATE TABLE agent_checkpoints (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(), tenant_id uuid NOT NULL,
  agent_run_id uuid NOT NULL, sequence bigint NOT NULL CHECK (sequence > 0),
  phase varchar(100) NOT NULL, state_ref varchar(1000) NOT NULL, state_hash varchar(128) NOT NULL,
  created_at timestamptz NOT NULL DEFAULT now(),
  CONSTRAINT fk_checkpoints_run FOREIGN KEY (tenant_id, agent_run_id) REFERENCES agent_runs (tenant_id, id),
  CONSTRAINT uq_checkpoints_sequence UNIQUE (tenant_id, agent_run_id, sequence),
  CONSTRAINT uq_checkpoints_scope UNIQUE (tenant_id, id)
);

CREATE TABLE knowledge_citations (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(), tenant_id uuid NOT NULL,
  agent_run_id uuid NOT NULL, chunk_id uuid NOT NULL, document_version_id uuid NOT NULL,
  start_page integer NOT NULL CHECK (start_page > 0), end_page integer NOT NULL CHECK (end_page >= start_page),
  excerpt_hash varchar(128) NOT NULL, created_at timestamptz NOT NULL DEFAULT now(),
  CONSTRAINT fk_citations_run FOREIGN KEY (tenant_id, agent_run_id) REFERENCES agent_runs (tenant_id, id),
  CONSTRAINT fk_citations_chunk FOREIGN KEY (tenant_id, chunk_id, document_version_id)
    REFERENCES document_chunks (tenant_id, id, document_version_id),
  CONSTRAINT fk_citations_document FOREIGN KEY (tenant_id, document_version_id)
    REFERENCES document_versions (tenant_id, id),
  CONSTRAINT uq_citations_scope UNIQUE (tenant_id, id)
);

CREATE TABLE retrieval_queries (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(), tenant_id uuid NOT NULL,
  agent_run_id uuid NOT NULL, snapshot_id uuid NOT NULL, query_hash varchar(128) NOT NULL,
  filters jsonb NOT NULL DEFAULT '{}'::jsonb, result_refs uuid[] NOT NULL DEFAULT ARRAY[]::uuid[],
  latency_millis bigint NOT NULL CHECK (latency_millis >= 0), model_versions jsonb NOT NULL DEFAULT '{}'::jsonb,
  created_at timestamptz NOT NULL DEFAULT now(), expires_at timestamptz NOT NULL,
  CONSTRAINT fk_retrieval_queries_run FOREIGN KEY (tenant_id, agent_run_id) REFERENCES agent_runs (tenant_id, id),
  CONSTRAINT uq_retrieval_queries_scope UNIQUE (tenant_id, id)
);

CREATE INDEX ix_agent_runs_ticket ON agent_runs (tenant_id, ticket_id, created_at DESC, id);
CREATE INDEX ix_agent_runs_worker ON agent_runs (status, next_attempt_at, created_at);
CREATE INDEX ix_citations_run ON knowledge_citations (tenant_id, agent_run_id, created_at);
CREATE INDEX ix_retrieval_queries_expiry ON retrieval_queries (tenant_id, expires_at);
