CREATE EXTENSION IF NOT EXISTS pgcrypto;

CREATE TABLE tenants (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  tenant_id uuid NOT NULL,
  name varchar(200) NOT NULL,
  status varchar(32) NOT NULL,
  settings_version bigint NOT NULL DEFAULT 0 CHECK (settings_version >= 0),
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now(),
  CONSTRAINT ck_tenants_self_scope CHECK (tenant_id = id),
  CONSTRAINT ck_tenants_status CHECK (status IN ('ACTIVE', 'SUSPENDED', 'CLOSED')),
  CONSTRAINT uq_tenants_scope UNIQUE (tenant_id, id)
);

-- 即使每个生产租户使用独立数据库，所有关系仍携带 tenant_id，防止恢复或误导入造成跨租户拼接。
CREATE TABLE app_users (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  tenant_id uuid NOT NULL,
  issuer varchar(500) NOT NULL,
  external_subject varchar(500) NOT NULL,
  display_name varchar(200) NOT NULL,
  email varchar(320),
  status varchar(32) NOT NULL,
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now(),
  CONSTRAINT fk_app_users_tenant FOREIGN KEY (tenant_id) REFERENCES tenants (id),
  CONSTRAINT ck_app_users_status CHECK (status IN ('ACTIVE', 'DISABLED')),
  CONSTRAINT uq_app_users_subject UNIQUE (tenant_id, issuer, external_subject),
  CONSTRAINT uq_app_users_scope UNIQUE (tenant_id, id)
);

CREATE TABLE roles (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  tenant_id uuid NOT NULL,
  name varchar(120) NOT NULL,
  permission_set jsonb NOT NULL DEFAULT '[]'::jsonb,
  status varchar(32) NOT NULL,
  version bigint NOT NULL DEFAULT 0 CHECK (version >= 0),
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now(),
  CONSTRAINT fk_roles_tenant FOREIGN KEY (tenant_id) REFERENCES tenants (id),
  CONSTRAINT ck_roles_status CHECK (status IN ('ACTIVE', 'DISABLED')),
  CONSTRAINT uq_roles_name UNIQUE (tenant_id, name),
  CONSTRAINT uq_roles_scope UNIQUE (tenant_id, id)
);

CREATE TABLE tenant_memberships (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  tenant_id uuid NOT NULL,
  user_id uuid NOT NULL,
  status varchar(32) NOT NULL,
  version bigint NOT NULL DEFAULT 0 CHECK (version >= 0),
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now(),
  CONSTRAINT fk_memberships_tenant FOREIGN KEY (tenant_id) REFERENCES tenants (id),
  CONSTRAINT fk_memberships_user FOREIGN KEY (tenant_id, user_id)
    REFERENCES app_users (tenant_id, id),
  CONSTRAINT ck_memberships_status CHECK (status IN ('ACTIVE', 'SUSPENDED', 'REVOKED')),
  CONSTRAINT uq_memberships_user UNIQUE (tenant_id, user_id),
  CONSTRAINT uq_memberships_scope UNIQUE (tenant_id, id)
);

CREATE TABLE group_role_mappings (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  tenant_id uuid NOT NULL,
  group_id varchar(500) NOT NULL,
  role_id uuid NOT NULL,
  object_scope varchar(500) NOT NULL DEFAULT '*',
  status varchar(32) NOT NULL,
  version bigint NOT NULL DEFAULT 0 CHECK (version >= 0),
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now(),
  CONSTRAINT fk_group_roles_tenant FOREIGN KEY (tenant_id) REFERENCES tenants (id),
  CONSTRAINT fk_group_roles_role FOREIGN KEY (tenant_id, role_id)
    REFERENCES roles (tenant_id, id),
  CONSTRAINT ck_group_roles_status CHECK (status IN ('ACTIVE', 'DISABLED')),
  CONSTRAINT uq_group_roles_mapping UNIQUE (tenant_id, group_id, role_id, object_scope),
  CONSTRAINT uq_group_roles_scope UNIQUE (tenant_id, id)
);

CREATE TABLE tenant_membership_roles (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  tenant_id uuid NOT NULL,
  membership_id uuid NOT NULL,
  role_id uuid NOT NULL,
  created_at timestamptz NOT NULL DEFAULT now(),
  CONSTRAINT fk_membership_roles_membership FOREIGN KEY (tenant_id, membership_id)
    REFERENCES tenant_memberships (tenant_id, id),
  CONSTRAINT fk_membership_roles_role FOREIGN KEY (tenant_id, role_id)
    REFERENCES roles (tenant_id, id),
  CONSTRAINT uq_membership_roles_binding UNIQUE (tenant_id, membership_id, role_id),
  CONSTRAINT uq_membership_roles_scope UNIQUE (tenant_id, id)
);

CREATE TABLE user_preferences (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  tenant_id uuid NOT NULL,
  user_id uuid NOT NULL,
  timezone varchar(100) NOT NULL DEFAULT 'UTC',
  locale varchar(35) NOT NULL DEFAULT 'zh-CN',
  notification_policy jsonb NOT NULL DEFAULT '{}'::jsonb,
  version bigint NOT NULL DEFAULT 0 CHECK (version >= 0),
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now(),
  CONSTRAINT fk_preferences_tenant FOREIGN KEY (tenant_id) REFERENCES tenants (id),
  CONSTRAINT fk_preferences_user FOREIGN KEY (tenant_id, user_id)
    REFERENCES app_users (tenant_id, id),
  CONSTRAINT uq_preferences_user UNIQUE (tenant_id, user_id),
  CONSTRAINT uq_preferences_scope UNIQUE (tenant_id, id)
);

CREATE TABLE identity_sources (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(), tenant_id uuid NOT NULL,
  name varchar(200) NOT NULL, source_type varchar(32) NOT NULL, status varchar(32) NOT NULL,
  non_secret_config jsonb NOT NULL DEFAULT '{}'::jsonb, secret_ref varchar(1000),
  version bigint NOT NULL DEFAULT 0 CHECK (version >= 0), last_synced_at timestamptz,
  created_at timestamptz NOT NULL DEFAULT now(), updated_at timestamptz NOT NULL DEFAULT now(),
  CONSTRAINT fk_identity_sources_tenant FOREIGN KEY (tenant_id) REFERENCES tenants (id),
  CONSTRAINT ck_identity_sources_type CHECK (source_type IN ('OIDC','SCIM')),
  CONSTRAINT ck_identity_sources_status CHECK (status IN ('ACTIVE','DISABLED')),
  CONSTRAINT uq_identity_sources_name UNIQUE (tenant_id, name),
  CONSTRAINT uq_identity_sources_scope UNIQUE (tenant_id, id)
);

CREATE TABLE identity_groups (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(), tenant_id uuid NOT NULL,
  identity_source_id uuid NOT NULL, external_group_id varchar(500) NOT NULL,
  name varchar(500) NOT NULL, status varchar(32) NOT NULL, last_synced_at timestamptz,
  created_at timestamptz NOT NULL DEFAULT now(), updated_at timestamptz NOT NULL DEFAULT now(),
  CONSTRAINT fk_identity_groups_source FOREIGN KEY (tenant_id, identity_source_id)
    REFERENCES identity_sources (tenant_id, id),
  CONSTRAINT ck_identity_groups_status CHECK (status IN ('ACTIVE','DISABLED')),
  CONSTRAINT uq_identity_groups_external UNIQUE (tenant_id, identity_source_id, external_group_id),
  CONSTRAINT uq_identity_groups_scope UNIQUE (tenant_id, id)
);

CREATE TABLE identity_syncs (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(), tenant_id uuid NOT NULL,
  identity_source_id uuid NOT NULL, status varchar(32) NOT NULL,
  difference_summary jsonb NOT NULL DEFAULT '{}'::jsonb, failure_summary text,
  created_at timestamptz NOT NULL DEFAULT now(), updated_at timestamptz NOT NULL DEFAULT now(),
  completed_at timestamptz,
  CONSTRAINT fk_identity_syncs_source FOREIGN KEY (tenant_id, identity_source_id)
    REFERENCES identity_sources (tenant_id, id),
  CONSTRAINT ck_identity_syncs_status CHECK (status IN ('QUEUED','RUNNING','SUCCEEDED','FAILED','CANCELLED')),
  CONSTRAINT uq_identity_syncs_scope UNIQUE (tenant_id, id)
);

CREATE INDEX ix_memberships_status ON tenant_memberships (tenant_id, status, updated_at DESC);
CREATE INDEX ix_group_roles_group ON group_role_mappings (tenant_id, group_id, status);
CREATE INDEX ix_identity_syncs_status ON identity_syncs (tenant_id, status, created_at);
CREATE UNIQUE INDEX uq_tenants_single_active ON tenants ((true)) WHERE status = 'ACTIVE';
