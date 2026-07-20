CREATE TABLE ticket_queues (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  tenant_id uuid NOT NULL,
  name varchar(200) NOT NULL,
  normalized_name varchar(200) NOT NULL,
  member_policy jsonb NOT NULL DEFAULT '{}'::jsonb,
  status varchar(32) NOT NULL,
  version bigint NOT NULL DEFAULT 0 CHECK (version >= 0),
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now(),
  CONSTRAINT fk_ticket_queues_tenant FOREIGN KEY (tenant_id) REFERENCES tenants (id),
  CONSTRAINT ck_ticket_queues_status CHECK (status IN ('ACTIVE', 'DISABLED')),
  CONSTRAINT uq_ticket_queues_name UNIQUE (tenant_id, normalized_name),
  CONSTRAINT uq_ticket_queues_scope UNIQUE (tenant_id, id)
);

CREATE TABLE ticket_teams (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  tenant_id uuid NOT NULL,
  name varchar(200) NOT NULL,
  normalized_name varchar(200) NOT NULL,
  member_policy jsonb NOT NULL DEFAULT '{}'::jsonb,
  status varchar(32) NOT NULL,
  version bigint NOT NULL DEFAULT 0 CHECK (version >= 0),
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now(),
  CONSTRAINT fk_ticket_teams_tenant FOREIGN KEY (tenant_id) REFERENCES tenants (id),
  CONSTRAINT ck_ticket_teams_status CHECK (status IN ('ACTIVE', 'DISABLED')),
  CONSTRAINT uq_ticket_teams_name UNIQUE (tenant_id, normalized_name),
  CONSTRAINT uq_ticket_teams_scope UNIQUE (tenant_id, id)
);

CREATE TABLE tickets (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  tenant_id uuid NOT NULL,
  number varchar(64) NOT NULL,
  title varchar(500) NOT NULL,
  description text NOT NULL,
  status varchar(32) NOT NULL,
  priority varchar(32) NOT NULL,
  requester_id uuid NOT NULL,
  queue_id uuid,
  team_id uuid,
  assignee_id uuid,
  category varchar(200),
  labels jsonb NOT NULL DEFAULT '[]'::jsonb,
  custom_fields jsonb NOT NULL DEFAULT '{}'::jsonb,
  version bigint NOT NULL DEFAULT 0 CHECK (version >= 0),
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now(),
  resolved_at timestamptz,
  closed_at timestamptz,
  deleted_at timestamptz,
  CONSTRAINT fk_tickets_tenant FOREIGN KEY (tenant_id) REFERENCES tenants (id),
  CONSTRAINT fk_tickets_requester FOREIGN KEY (tenant_id, requester_id)
    REFERENCES app_users (tenant_id, id),
  CONSTRAINT fk_tickets_queue FOREIGN KEY (tenant_id, queue_id)
    REFERENCES ticket_queues (tenant_id, id),
  CONSTRAINT fk_tickets_team FOREIGN KEY (tenant_id, team_id)
    REFERENCES ticket_teams (tenant_id, id),
  CONSTRAINT fk_tickets_assignee FOREIGN KEY (tenant_id, assignee_id)
    REFERENCES app_users (tenant_id, id),
  CONSTRAINT ck_tickets_status CHECK (status IN (
    'OPEN', 'TRIAGING', 'WAITING_INFO', 'PLAN_READY', 'WAITING_APPROVAL', 'EXECUTING',
    'VERIFYING', 'RESOLVED', 'FAILED', 'ESCALATED', 'REJECTED', 'CLOSED')),
  CONSTRAINT ck_tickets_priority CHECK (priority IN ('LOW', 'MEDIUM', 'HIGH', 'URGENT')),
  CONSTRAINT uq_tickets_number UNIQUE (tenant_id, number),
  CONSTRAINT uq_tickets_scope UNIQUE (tenant_id, id)
);

CREATE TABLE ticket_external_references (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  tenant_id uuid NOT NULL,
  ticket_id uuid NOT NULL,
  type varchar(100) NOT NULL,
  value_hash varchar(128) NOT NULL,
  display_value varchar(500),
  sensitivity varchar(32) NOT NULL,
  created_at timestamptz NOT NULL DEFAULT now(),
  CONSTRAINT fk_ticket_refs_ticket FOREIGN KEY (tenant_id, ticket_id)
    REFERENCES tickets (tenant_id, id),
  CONSTRAINT uq_ticket_refs_value UNIQUE (tenant_id, type, value_hash, ticket_id),
  CONSTRAINT uq_ticket_refs_scope UNIQUE (tenant_id, id)
);

CREATE TABLE ticket_messages (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  tenant_id uuid NOT NULL,
  ticket_id uuid NOT NULL,
  sequence bigint NOT NULL CHECK (sequence > 0),
  type varchar(32) NOT NULL,
  visibility varchar(32) NOT NULL,
  content text NOT NULL,
  author_id uuid,
  author_type varchar(50) NOT NULL,
  author_display_name varchar(200),
  created_at timestamptz NOT NULL DEFAULT now(),
  CONSTRAINT fk_ticket_messages_ticket FOREIGN KEY (tenant_id, ticket_id)
    REFERENCES tickets (tenant_id, id),
  CONSTRAINT ck_ticket_messages_type CHECK (type IN (
    'USER_MESSAGE', 'STAFF_REPLY', 'INTERNAL_NOTE', 'AGENT_MESSAGE', 'SYSTEM_NOTICE')),
  CONSTRAINT ck_ticket_messages_visibility CHECK (visibility IN ('REQUESTER_VISIBLE', 'INTERNAL')),
  CONSTRAINT uq_ticket_messages_sequence UNIQUE (tenant_id, ticket_id, sequence),
  CONSTRAINT uq_ticket_messages_scope UNIQUE (tenant_id, id)
);

-- 事件没有 updated_at/deleted_at，数据库结构直接表达“只追加事实”，不为后续覆盖更新提供入口字段。
CREATE TABLE ticket_events (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  tenant_id uuid NOT NULL,
  ticket_id uuid NOT NULL,
  sequence bigint NOT NULL CHECK (sequence > 0),
  event_type varchar(100) NOT NULL,
  from_status varchar(32),
  to_status varchar(32),
  payload jsonb NOT NULL DEFAULT '{}'::jsonb,
  actor_id uuid,
  actor_type varchar(50) NOT NULL,
  actor_display_name varchar(200),
  occurred_at timestamptz NOT NULL DEFAULT now(),
  CONSTRAINT fk_ticket_events_ticket FOREIGN KEY (tenant_id, ticket_id)
    REFERENCES tickets (tenant_id, id),
  CONSTRAINT uq_ticket_events_sequence UNIQUE (tenant_id, ticket_id, sequence),
  CONSTRAINT uq_ticket_events_scope UNIQUE (tenant_id, id)
);

CREATE TABLE attachments (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  tenant_id uuid NOT NULL,
  ticket_id uuid NOT NULL,
  storage_object_id varchar(1000) NOT NULL,
  file_name varchar(500) NOT NULL,
  media_type varchar(255) NOT NULL,
  size_bytes bigint NOT NULL CHECK (size_bytes >= 0),
  content_hash varchar(128) NOT NULL,
  scan_status varchar(32) NOT NULL,
  created_at timestamptz NOT NULL DEFAULT now(),
  deleted_at timestamptz,
  CONSTRAINT fk_attachments_ticket FOREIGN KEY (tenant_id, ticket_id)
    REFERENCES tickets (tenant_id, id),
  CONSTRAINT ck_attachments_scan CHECK (scan_status IN ('PENDING', 'CLEAN', 'INFECTED', 'FAILED')),
  CONSTRAINT uq_attachments_scope UNIQUE (tenant_id, id)
);

CREATE TABLE upload_sessions (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  tenant_id uuid NOT NULL,
  target_type varchar(100) NOT NULL,
  provisional_target_id uuid,
  validation_policy_version varchar(100) NOT NULL,
  status varchar(32) NOT NULL,
  expected_hash varchar(128),
  observed_hash varchar(128),
  observed_media_type varchar(255),
  storage_temp_ref varchar(1000) NOT NULL,
  expires_at timestamptz NOT NULL,
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now(),
  CONSTRAINT fk_upload_sessions_tenant FOREIGN KEY (tenant_id) REFERENCES tenants (id),
  CONSTRAINT ck_upload_sessions_status CHECK (status IN (
    'CREATED', 'UPLOADING', 'UPLOADED', 'VERIFYING', 'CONFIRMED', 'REJECTED', 'EXPIRED', 'ABORTED')),
  CONSTRAINT uq_upload_sessions_scope UNIQUE (tenant_id, id)
);

CREATE INDEX ix_tickets_status ON tickets (tenant_id, status, updated_at DESC, id);
CREATE INDEX ix_tickets_assignee ON tickets (tenant_id, assignee_id, status, updated_at DESC);
CREATE INDEX ix_ticket_events_type ON ticket_events (tenant_id, event_type, occurred_at DESC);
CREATE INDEX ix_upload_sessions_expiry ON upload_sessions (tenant_id, status, expires_at);
