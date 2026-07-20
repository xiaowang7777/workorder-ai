CREATE TABLE connectors (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(), tenant_id uuid NOT NULL,
  name varchar(200) NOT NULL, normalized_name varchar(200) NOT NULL, type varchar(32) NOT NULL,
  base_url varchar(1000), auth_type varchar(100) NOT NULL, secret_ref varchar(1000),
  status varchar(32) NOT NULL, health_status varchar(32) NOT NULL, active_snapshot_id uuid,
  version bigint NOT NULL DEFAULT 0 CHECK (version >= 0),
  created_at timestamptz NOT NULL DEFAULT now(), updated_at timestamptz NOT NULL DEFAULT now(),
  retired_at timestamptz,
  CONSTRAINT fk_connectors_tenant FOREIGN KEY (tenant_id) REFERENCES tenants (id),
  CONSTRAINT ck_connectors_type CHECK (type IN ('MCP_STREAMABLE_HTTP','HTTP','GRPC')),
  CONSTRAINT ck_connectors_status CHECK (status IN ('DRAFT','READY','ACTIVE','DISABLED','RETIRED')),
  CONSTRAINT ck_connectors_health CHECK (health_status IN ('UNKNOWN','HEALTHY','DEGRADED','UNHEALTHY','DISABLED')),
  CONSTRAINT uq_connectors_name UNIQUE (tenant_id, normalized_name),
  CONSTRAINT uq_connectors_scope UNIQUE (tenant_id, id)
);

CREATE TABLE connector_snapshots (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(), tenant_id uuid NOT NULL,
  connector_id uuid NOT NULL, sequence bigint NOT NULL CHECK (sequence > 0),
  definition_set_hash varchar(128) NOT NULL, status varchar(32) NOT NULL,
  review_summary jsonb NOT NULL DEFAULT '{}'::jsonb,
  created_at timestamptz NOT NULL DEFAULT now(), published_at timestamptz,
  CONSTRAINT fk_connector_snapshots_connector FOREIGN KEY (tenant_id, connector_id)
    REFERENCES connectors (tenant_id, id),
  CONSTRAINT ck_connector_snapshots_status CHECK (status IN ('DRAFT','VALIDATING','READY','ACTIVE','REJECTED','RETIRED')),
  CONSTRAINT uq_connector_snapshots_sequence UNIQUE (tenant_id, connector_id, sequence),
  CONSTRAINT uq_connector_snapshots_scope UNIQUE (tenant_id, id),
  CONSTRAINT uq_connector_snapshots_owner UNIQUE (tenant_id, id, connector_id)
);

CREATE TABLE connector_syncs (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(), tenant_id uuid NOT NULL,
  connector_id uuid NOT NULL, status varchar(32) NOT NULL,
  attempt integer NOT NULL DEFAULT 0 CHECK (attempt >= 0), failure_summary text,
  created_at timestamptz NOT NULL DEFAULT now(), updated_at timestamptz NOT NULL DEFAULT now(),
  completed_at timestamptz,
  CONSTRAINT fk_connector_syncs_connector FOREIGN KEY (tenant_id, connector_id)
    REFERENCES connectors (tenant_id, id),
  CONSTRAINT ck_connector_syncs_status CHECK (status IN ('QUEUED','RUNNING','SUCCEEDED','FAILED','CANCELLED')),
  CONSTRAINT uq_connector_syncs_scope UNIQUE (tenant_id, id)
);

CREATE TABLE connector_tests (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(), tenant_id uuid NOT NULL,
  connector_id uuid NOT NULL, status varchar(32) NOT NULL, phase varchar(100) NOT NULL,
  latency_millis bigint, failure_summary text,
  created_at timestamptz NOT NULL DEFAULT now(), updated_at timestamptz NOT NULL DEFAULT now(),
  completed_at timestamptz,
  CONSTRAINT fk_connector_tests_connector FOREIGN KEY (tenant_id, connector_id)
    REFERENCES connectors (tenant_id, id),
  CONSTRAINT ck_connector_tests_status CHECK (status IN ('QUEUED','RUNNING','SUCCEEDED','FAILED','CANCELLED')),
  CONSTRAINT uq_connector_tests_scope UNIQUE (tenant_id, id)
);

CREATE TABLE contract_artifacts (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(), tenant_id uuid NOT NULL,
  connector_id uuid NOT NULL, artifact_type varchar(32) NOT NULL,
  storage_object_id varchar(1000) NOT NULL, content_hash varchar(128) NOT NULL,
  scan_status varchar(32) NOT NULL, created_at timestamptz NOT NULL DEFAULT now(), deleted_at timestamptz,
  CONSTRAINT fk_contract_artifacts_connector FOREIGN KEY (tenant_id, connector_id)
    REFERENCES connectors (tenant_id, id),
  CONSTRAINT ck_contract_artifacts_type CHECK (artifact_type IN ('OPENAPI','PROTO_DESCRIPTOR','MANUAL_SCHEMA')),
  CONSTRAINT ck_contract_artifacts_scan CHECK (scan_status IN ('PENDING','CLEAN','INFECTED','FAILED')),
  CONSTRAINT uq_contract_artifacts_hash UNIQUE (tenant_id, connector_id, content_hash),
  CONSTRAINT uq_contract_artifacts_scope UNIQUE (tenant_id, id)
);

CREATE TABLE contract_imports (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(), tenant_id uuid NOT NULL,
  connector_id uuid NOT NULL, contract_artifact_id uuid,
  source_type varchar(32) NOT NULL, status varchar(32) NOT NULL,
  mapping_options jsonb NOT NULL DEFAULT '{}'::jsonb, result_summary jsonb NOT NULL DEFAULT '{}'::jsonb,
  failure_summary text, created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now(), completed_at timestamptz,
  CONSTRAINT fk_contract_imports_connector FOREIGN KEY (tenant_id, connector_id)
    REFERENCES connectors (tenant_id, id),
  CONSTRAINT fk_contract_imports_artifact FOREIGN KEY (tenant_id, contract_artifact_id)
    REFERENCES contract_artifacts (tenant_id, id),
  CONSTRAINT ck_contract_imports_source CHECK (source_type IN ('OPENAPI','MANUAL_SCHEMA','PROTO_DESCRIPTOR')),
  CONSTRAINT ck_contract_imports_status CHECK (status IN ('QUEUED','PARSING','VALIDATING','SUCCEEDED','FAILED','CANCELLED')),
  CONSTRAINT uq_contract_imports_scope UNIQUE (tenant_id, id)
);

CREATE TABLE tool_candidate_reviews (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(), tenant_id uuid NOT NULL,
  connector_snapshot_id uuid NOT NULL, source_tool_ref varchar(1000) NOT NULL,
  status varchar(32) NOT NULL, effect_type varchar(32) NOT NULL,
  idempotency_capability varchar(32) NOT NULL, evidence_ref varchar(1000),
  reviewer_id uuid, reviewed_at timestamptz,
  CONSTRAINT fk_tool_reviews_snapshot FOREIGN KEY (tenant_id, connector_snapshot_id)
    REFERENCES connector_snapshots (tenant_id, id),
  CONSTRAINT ck_tool_reviews_status CHECK (status IN ('PENDING','APPROVED','REJECTED')),
  CONSTRAINT ck_tool_reviews_effect CHECK (effect_type IN ('READ','WRITE','CRITICAL')),
  CONSTRAINT ck_tool_reviews_idempotency CHECK (idempotency_capability IN ('NONE','CLIENT_KEY','PROVIDER_KEY','QUERYABLE_OPERATION')),
  CONSTRAINT uq_tool_reviews_source UNIQUE (tenant_id, connector_snapshot_id, source_tool_ref),
  CONSTRAINT uq_tool_reviews_scope UNIQUE (tenant_id, id)
);

CREATE TABLE tool_definitions (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(), tenant_id uuid NOT NULL,
  connector_id uuid NOT NULL, source_name varchar(500) NOT NULL, platform_name varchar(500) NOT NULL,
  status varchar(32) NOT NULL, emergency_disabled_at timestamptz,
  version bigint NOT NULL DEFAULT 0 CHECK (version >= 0),
  created_at timestamptz NOT NULL DEFAULT now(), updated_at timestamptz NOT NULL DEFAULT now(),
  CONSTRAINT fk_tool_definitions_connector FOREIGN KEY (tenant_id, connector_id)
    REFERENCES connectors (tenant_id, id),
  CONSTRAINT ck_tool_definitions_status CHECK (status IN ('DISCOVERED','DRAFT','TESTING','READY','ACTIVE','DISABLED','RETIRED')),
  CONSTRAINT uq_tool_definitions_name UNIQUE (tenant_id, platform_name),
  CONSTRAINT uq_tool_definitions_source UNIQUE (tenant_id, connector_id, source_name),
  CONSTRAINT uq_tool_definitions_scope UNIQUE (tenant_id, id)
);

CREATE TABLE tool_versions (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(), tenant_id uuid NOT NULL,
  tool_id uuid NOT NULL, version_number bigint NOT NULL CHECK (version_number > 0),
  input_schema jsonb NOT NULL, output_schema jsonb NOT NULL, definition_hash varchar(128) NOT NULL,
  source_snapshot_id uuid NOT NULL, effect_type varchar(32) NOT NULL,
  idempotency_capability varchar(32) NOT NULL, approval_contract jsonb NOT NULL DEFAULT '{}'::jsonb,
  evidence_ref varchar(1000), reviewed_by uuid, created_at timestamptz NOT NULL DEFAULT now(),
  CONSTRAINT fk_tool_versions_tool FOREIGN KEY (tenant_id, tool_id) REFERENCES tool_definitions (tenant_id, id),
  CONSTRAINT fk_tool_versions_snapshot FOREIGN KEY (tenant_id, source_snapshot_id)
    REFERENCES connector_snapshots (tenant_id, id),
  CONSTRAINT ck_tool_versions_effect CHECK (effect_type IN ('READ','WRITE','CRITICAL')),
  CONSTRAINT ck_tool_versions_idempotency CHECK (idempotency_capability IN ('NONE','CLIENT_KEY','PROVIDER_KEY','QUERYABLE_OPERATION')),
  CONSTRAINT uq_tool_versions_number UNIQUE (tenant_id, tool_id, version_number),
  CONSTRAINT uq_tool_versions_hash UNIQUE (tenant_id, tool_id, definition_hash),
  CONSTRAINT uq_tool_versions_scope UNIQUE (tenant_id, id)
);

CREATE TABLE connector_snapshot_tool_versions (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(), tenant_id uuid NOT NULL,
  connector_snapshot_id uuid NOT NULL, tool_version_id uuid NOT NULL,
  ordinal integer NOT NULL CHECK (ordinal >= 0), definition_hash varchar(128) NOT NULL,
  added_at timestamptz NOT NULL DEFAULT now(),
  CONSTRAINT fk_connector_snapshot_tools_snapshot FOREIGN KEY (tenant_id, connector_snapshot_id)
    REFERENCES connector_snapshots (tenant_id, id),
  CONSTRAINT fk_connector_snapshot_tools_version FOREIGN KEY (tenant_id, tool_version_id)
    REFERENCES tool_versions (tenant_id, id),
  CONSTRAINT uq_connector_snapshot_tools_version UNIQUE (tenant_id, connector_snapshot_id, tool_version_id),
  CONSTRAINT uq_connector_snapshot_tools_ordinal UNIQUE (tenant_id, connector_snapshot_id, ordinal),
  CONSTRAINT uq_connector_snapshot_tools_scope UNIQUE (tenant_id, id)
);

CREATE TABLE tool_policy_versions (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(), tenant_id uuid NOT NULL,
  tool_id uuid NOT NULL, version_number bigint NOT NULL CHECK (version_number > 0),
  risk varchar(32) NOT NULL, minimum_approval_mode varchar(32) NOT NULL,
  roles jsonb NOT NULL DEFAULT '[]'::jsonb, retry_policy jsonb NOT NULL DEFAULT '{}'::jsonb,
  result_rules jsonb NOT NULL DEFAULT '{}'::jsonb, content_hash varchar(128) NOT NULL,
  created_at timestamptz NOT NULL DEFAULT now(), published_at timestamptz,
  CONSTRAINT fk_tool_policies_tool FOREIGN KEY (tenant_id, tool_id) REFERENCES tool_definitions (tenant_id, id),
  CONSTRAINT ck_tool_policies_risk CHECK (risk IN ('LOW','MEDIUM','HIGH','CRITICAL')),
  CONSTRAINT ck_tool_policies_approval CHECK (minimum_approval_mode IN ('NONE','OPTIONAL','REQUIRED','DENY')),
  CONSTRAINT ck_tool_policies_critical_deny CHECK (risk <> 'CRITICAL' OR minimum_approval_mode = 'DENY'),
  CONSTRAINT uq_tool_policies_number UNIQUE (tenant_id, tool_id, version_number),
  CONSTRAINT uq_tool_policies_hash UNIQUE (tenant_id, tool_id, content_hash),
  CONSTRAINT uq_tool_policies_scope UNIQUE (tenant_id, id)
);

CREATE TABLE tool_emergency_reviews (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(), tenant_id uuid NOT NULL,
  tool_id uuid NOT NULL, root_cause text NOT NULL, impact text NOT NULL,
  recovery_proposal text NOT NULL, status varchar(32) NOT NULL,
  reviewer_id uuid, created_at timestamptz NOT NULL DEFAULT now(), reviewed_at timestamptz,
  CONSTRAINT fk_tool_emergency_reviews_tool FOREIGN KEY (tenant_id, tool_id)
    REFERENCES tool_definitions (tenant_id, id),
  CONSTRAINT ck_tool_emergency_reviews_status CHECK (status IN ('PENDING','APPROVED','REJECTED')),
  CONSTRAINT uq_tool_emergency_reviews_scope UNIQUE (tenant_id, id)
);

ALTER TABLE connectors ADD CONSTRAINT fk_connectors_active_snapshot
  FOREIGN KEY (tenant_id, active_snapshot_id, id)
  REFERENCES connector_snapshots (tenant_id, id, connector_id);
ALTER TABLE tool_catalog_snapshot_members ADD CONSTRAINT fk_tool_catalog_members_version
  FOREIGN KEY (tenant_id, tool_version_id) REFERENCES tool_versions (tenant_id, id);
ALTER TABLE policy_snapshot_members ADD CONSTRAINT fk_policy_members_version
  FOREIGN KEY (tenant_id, policy_version_id) REFERENCES tool_policy_versions (tenant_id, id);

CREATE TABLE tool_executions (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(), tenant_id uuid NOT NULL,
  agent_run_id uuid NOT NULL, ticket_id uuid NOT NULL, tool_version_id uuid NOT NULL,
  policy_version_id uuid NOT NULL, action_scope varchar(500) NOT NULL, status varchar(32) NOT NULL,
  argument_hash varchar(128) NOT NULL, expected_effect_hash varchar(128) NOT NULL,
  arguments_ref varchar(1000) NOT NULL, result_ref varchar(1000), idempotency_key varchar(500) NOT NULL,
  trace_id varchar(200) NOT NULL, upstream_operation_id varchar(500),
  failure_code varchar(100), failure_summary text, failure_retryable boolean, next_attempt_at timestamptz,
  created_at timestamptz NOT NULL DEFAULT now(), updated_at timestamptz NOT NULL DEFAULT now(),
  completed_at timestamptz,
  CONSTRAINT fk_tool_executions_run FOREIGN KEY (tenant_id, agent_run_id) REFERENCES agent_runs (tenant_id, id),
  CONSTRAINT fk_tool_executions_ticket FOREIGN KEY (tenant_id, ticket_id) REFERENCES tickets (tenant_id, id),
  CONSTRAINT fk_tool_executions_tool FOREIGN KEY (tenant_id, tool_version_id) REFERENCES tool_versions (tenant_id, id),
  CONSTRAINT fk_tool_executions_policy FOREIGN KEY (tenant_id, policy_version_id)
    REFERENCES tool_policy_versions (tenant_id, id),
  CONSTRAINT ck_tool_executions_status CHECK (status IN (
    'PENDING_POLICY','WAITING_APPROVAL','READY','EXECUTING','SUCCEEDED','FAILED','UNKNOWN','REJECTED','CANCELLED')),
  CONSTRAINT uq_tool_executions_idempotency UNIQUE (tenant_id, tool_version_id, action_scope, idempotency_key),
  CONSTRAINT uq_tool_executions_scope UNIQUE (tenant_id, id)
);

CREATE TABLE approvals (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(), tenant_id uuid NOT NULL,
  execution_id uuid NOT NULL, connector_id uuid NOT NULL, provider varchar(100) NOT NULL,
  external_approval_id varchar(500) NOT NULL, attempt integer NOT NULL CHECK (attempt > 0),
  is_current boolean NOT NULL DEFAULT true, status varchar(32) NOT NULL,
  argument_hash varchar(128) NOT NULL, expected_effect_hash varchar(128) NOT NULL,
  tool_version_id uuid NOT NULL, policy_version_id uuid NOT NULL,
  actor_id uuid, actor_type varchar(50) NOT NULL, actor_display_name varchar(200), ticket_id uuid NOT NULL,
  expires_at timestamptz, evidence_hash varchar(128), last_queried_at timestamptz,
  created_at timestamptz NOT NULL DEFAULT now(),
  CONSTRAINT fk_approvals_execution FOREIGN KEY (tenant_id, execution_id) REFERENCES tool_executions (tenant_id, id),
  CONSTRAINT fk_approvals_connector FOREIGN KEY (tenant_id, connector_id) REFERENCES connectors (tenant_id, id),
  CONSTRAINT fk_approvals_tool FOREIGN KEY (tenant_id, tool_version_id) REFERENCES tool_versions (tenant_id, id),
  CONSTRAINT fk_approvals_policy FOREIGN KEY (tenant_id, policy_version_id)
    REFERENCES tool_policy_versions (tenant_id, id),
  CONSTRAINT fk_approvals_ticket FOREIGN KEY (tenant_id, ticket_id) REFERENCES tickets (tenant_id, id),
  CONSTRAINT ck_approvals_status CHECK (status IN ('SUBMITTING','PENDING','APPROVED','REJECTED','EXPIRED','CANCELLED','UNKNOWN','STALE')),
  CONSTRAINT uq_approvals_attempt UNIQUE (tenant_id, execution_id, attempt),
  CONSTRAINT uq_approvals_external UNIQUE (tenant_id, connector_id, external_approval_id),
  CONSTRAINT uq_approvals_scope UNIQUE (tenant_id, id)
);

CREATE TABLE approval_observations (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(), tenant_id uuid NOT NULL,
  approval_id uuid NOT NULL, observed_status varchar(32) NOT NULL,
  evidence_hash varchar(128) NOT NULL, decision_summary text, observed_at timestamptz NOT NULL,
  CONSTRAINT fk_approval_observations_approval FOREIGN KEY (tenant_id, approval_id)
    REFERENCES approvals (tenant_id, id),
  CONSTRAINT ck_approval_observations_status CHECK (observed_status IN (
    'SUBMITTING','PENDING','APPROVED','REJECTED','EXPIRED','CANCELLED','UNKNOWN','STALE')),
  CONSTRAINT uq_approval_observations_evidence UNIQUE (tenant_id, approval_id, evidence_hash),
  CONSTRAINT uq_approval_observations_scope UNIQUE (tenant_id, id)
);

CREATE UNIQUE INDEX uq_approvals_current ON approvals (tenant_id, execution_id) WHERE is_current;

CREATE TABLE idempotency_records (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(), tenant_id uuid NOT NULL,
  scope varchar(200) NOT NULL, tool_version_id uuid, action_scope varchar(500) NOT NULL DEFAULT '',
  idempotency_key varchar(500) NOT NULL, request_hash varchar(128) NOT NULL,
  status varchar(32) NOT NULL, response_ref varchar(1000), expires_at timestamptz NOT NULL,
  created_at timestamptz NOT NULL DEFAULT now(), updated_at timestamptz NOT NULL DEFAULT now(),
  CONSTRAINT fk_idempotency_tenant FOREIGN KEY (tenant_id) REFERENCES tenants (id),
  CONSTRAINT fk_idempotency_tool FOREIGN KEY (tenant_id, tool_version_id) REFERENCES tool_versions (tenant_id, id),
  CONSTRAINT ck_idempotency_status CHECK (status IN ('PROCESSING','SUCCEEDED','FAILED','EXPIRED')),
  CONSTRAINT uq_idempotency_key UNIQUE NULLS NOT DISTINCT
    (tenant_id, scope, tool_version_id, action_scope, idempotency_key),
  CONSTRAINT uq_idempotency_scope UNIQUE (tenant_id, id)
);

CREATE TABLE execution_reconciliations (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(), tenant_id uuid NOT NULL,
  execution_id uuid NOT NULL, status varchar(32) NOT NULL,
  upstream_operation_id varchar(500), evidence_hash varchar(128), result_summary text,
  created_at timestamptz NOT NULL DEFAULT now(), completed_at timestamptz,
  CONSTRAINT fk_execution_reconciliations_execution FOREIGN KEY (tenant_id, execution_id)
    REFERENCES tool_executions (tenant_id, id),
  CONSTRAINT ck_execution_reconciliations_status CHECK (status IN ('QUEUED','RUNNING','SUCCEEDED','FAILED','CANCELLED')),
  CONSTRAINT uq_execution_reconciliations_scope UNIQUE (tenant_id, id)
);

CREATE UNIQUE INDEX uq_connector_snapshots_active ON connector_snapshots (tenant_id, connector_id) WHERE status = 'ACTIVE';
CREATE INDEX ix_connectors_status ON connectors (tenant_id, status, health_status);
CREATE INDEX ix_connector_syncs_worker ON connector_syncs (status, created_at);
CREATE INDEX ix_connector_tests_worker ON connector_tests (status, created_at);
CREATE INDEX ix_contract_imports_worker ON contract_imports (status, created_at);
CREATE INDEX ix_tool_definitions_connector ON tool_definitions (tenant_id, connector_id, status);
CREATE INDEX ix_tool_executions_ticket ON tool_executions (tenant_id, ticket_id, created_at DESC);
CREATE INDEX ix_tool_executions_worker ON tool_executions (status, next_attempt_at);
CREATE INDEX ix_approvals_status ON approvals (tenant_id, status, expires_at);
CREATE INDEX ix_idempotency_expiry ON idempotency_records (expires_at);
