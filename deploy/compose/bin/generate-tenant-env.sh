#!/usr/bin/env bash

set -euo pipefail

readonly DEFAULT_POSTGRES_IMAGE="pgvector/pgvector:0.8.2-pg17-bookworm"
readonly DEFAULT_REDIS_IMAGE="redis:7.4.9-alpine3.21"
readonly DEFAULT_MINIO_IMAGE="quay.io/minio/minio:RELEASE.2025-09-06T17-38-46Z"
readonly DEFAULT_API_IMAGE="workorder-api:0.1.0-SNAPSHOT"
readonly DEFAULT_WORKER_IMAGE="workorder-worker:0.1.0-SNAPSHOT"

usage() {
  cat <<'EOF'
用法：
  generate-tenant-env.sh \
    --tenant-slug <3-32 位 DNS 安全名称> \
    --tenant-id <UUID> \
    --api-port <1024-65535> \
    --secret-dir <绝对路径> \
    --output <env 文件路径>

脚本只生成非敏感配置和 Secret 文件引用，不创建或读取 Secret 明文。
EOF
}

fail() {
  printf '错误：%s\n' "$1" >&2
  exit 2
}

tenant_slug=""
tenant_id=""
api_port=""
secret_dir=""
output_file=""

while (($# > 0)); do
  case "$1" in
    --tenant-slug)
      (($# >= 2)) || fail "--tenant-slug 缺少值"
      tenant_slug="$2"
      shift 2
      ;;
    --tenant-id)
      (($# >= 2)) || fail "--tenant-id 缺少值"
      tenant_id="$2"
      shift 2
      ;;
    --api-port)
      (($# >= 2)) || fail "--api-port 缺少值"
      api_port="$2"
      shift 2
      ;;
    --secret-dir)
      (($# >= 2)) || fail "--secret-dir 缺少值"
      secret_dir="$2"
      shift 2
      ;;
    --output)
      (($# >= 2)) || fail "--output 缺少值"
      output_file="$2"
      shift 2
      ;;
    --help|-h)
      usage
      exit 0
      ;;
    *)
      fail "未知参数：$1"
      ;;
  esac
done

[[ "$tenant_slug" =~ ^[a-z][a-z0-9-]{1,30}[a-z0-9]$ ]] \
  || fail "tenant slug 必须为 3-32 位小写 DNS 安全名称"
[[ "$tenant_id" =~ ^[0-9A-Fa-f]{8}-[0-9A-Fa-f]{4}-[0-9A-Fa-f]{4}-[0-9A-Fa-f]{4}-[0-9A-Fa-f]{12}$ ]] \
  || fail "tenant id 必须为 UUID"
[[ "$api_port" =~ ^[0-9]+$ ]] \
  || fail "api port 必须为整数"
((api_port >= 1024 && api_port <= 65535)) \
  || fail "api port 必须位于 1024-65535"
[[ "$secret_dir" =~ ^/[A-Za-z0-9._/-]+$ ]] \
  || fail "secret dir 必须为不含空格的绝对路径"
[[ -n "$output_file" && "$output_file" != "-" ]] \
  || fail "output 必须是文件路径"

output_directory="$(dirname "$output_file")"
mkdir -p "$output_directory"

# 先写同目录临时文件再原子替换，避免生成中断后留下可被部署工具误读的半份配置。
temporary_file="$(mktemp "${output_file}.tmp.XXXXXX")"
cleanup() {
  rm -f "$temporary_file"
}
trap cleanup EXIT

cat >"$temporary_file" <<EOF
# 由 deploy/compose/bin/generate-tenant-env.sh 生成；只包含配置与 Secret 引用。
COMPOSE_PROJECT_NAME=workorder-${tenant_slug}
TENANT_SLUG=${tenant_slug}
TENANT_ID=${tenant_id}
API_PORT=${api_port}
POSTGRES_IMAGE=${DEFAULT_POSTGRES_IMAGE}
REDIS_IMAGE=${DEFAULT_REDIS_IMAGE}
MINIO_IMAGE=${DEFAULT_MINIO_IMAGE}
WORKORDER_API_IMAGE=${DEFAULT_API_IMAGE}
WORKORDER_WORKER_IMAGE=${DEFAULT_WORKER_IMAGE}
POSTGRES_DATABASE=workorder
POSTGRES_USER=workorder
OBJECT_STORAGE_BUCKET=workorder-${tenant_slug}
QUEUE_NAMESPACE=workorder:${tenant_slug}
POSTGRES_PASSWORD_FILE=${secret_dir}/postgres-password
REDIS_PASSWORD_FILE=${secret_dir}/redis-password
OBJECT_STORAGE_ACCESS_KEY_FILE=${secret_dir}/object-storage-access-key
OBJECT_STORAGE_SECRET_KEY_FILE=${secret_dir}/object-storage-secret-key
EOF

chmod 600 "$temporary_file"
mv "$temporary_file" "$output_file"
trap - EXIT

printf '已生成租户配置：%s\n' "$output_file"
printf '请在启动前由 Secret Manager 或运维流程提供 %s 下的 Secret 文件。\n' "$secret_dir"
