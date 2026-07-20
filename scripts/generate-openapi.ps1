param(
  [string]$Prd = "prd/api-and-data-contract.md",
  [string]$Output = "spec/openapi.yaml"
)

$ErrorActionPreference = "Stop"

function Quote-Yaml([string]$Value) {
  return "'" + $Value.Replace("'", "''") + "'"
}

function Operation-Id([string]$Method, [string]$Path) {
  $words = @($Method.ToLowerInvariant())
  foreach ($part in ($Path -split '/')) {
    if ([string]::IsNullOrWhiteSpace($part)) { continue }
    $clean = $part.Trim('{', '}') -replace '[^A-Za-z0-9]+', ' '
    foreach ($word in ($clean -split ' ')) {
      if ($word) { $words += $word.Substring(0, 1).ToUpperInvariant() + $word.Substring(1) }
    }
  }
  return $words -join ''
}

function Tag-For([string]$Path) {
  $first = ($Path.Trim('/') -split '/')[0]
  switch -Regex ($first) {
    '^(me|tenant|roles|memberships|groups|group-role-mappings|identity-)' { 'Identity'; break }
    '^(tickets|queues|teams)$' { 'Tickets'; break }
    '^agent-runs$' { 'Agent'; break }
    '^(knowledge-bases|documents|document-versions|processing-runs|retrieval-queries|citations|upload-sessions)$' { 'Knowledge'; break }
    '^(connectors|connector-|contract-imports)$' { 'Connectors'; break }
    '^(tools|tool-executions|approvals)$' { 'Execution'; break }
    '^audit-events$' { 'Audit'; break }
    '^config$' { 'Configuration'; break }
    '^health$' { 'Health'; break }
    default { 'Operations' }
  }
}

function Status-For([string]$Method, [string]$Path) {
  if ($Method -eq 'POST' -and $Path -match '(agent-runs|tests|syncs|rebuild|reprocess|contract-imports|tool-executions|refresh|reconcile|identity-syncs|exports)$') { return '202' }
  if ($Method -eq 'POST' -and $Path -match '^/(tickets|knowledge-bases|connectors|config/.+-profiles|config/prompt-versions|roles|memberships|teams|queues|group-role-mappings)$') { return '201' }
  if ($Method -eq 'DELETE') { return '204' }
  return '200'
}

function Request-Schema([string]$Method, [string]$Path) {
  if ($Method -eq 'POST' -and $Path -eq '/tickets') { return 'CreateTicketRequest' }
  if ($Method -eq 'PATCH' -and $Path -eq '/tickets/{ticketId}') { return 'UpdateTicketRequest' }
  if ($Path -eq '/tickets/{ticketId}/transitions') { return 'TicketTransitionRequest' }
  if ($Method -eq 'POST' -and $Path -eq '/tickets/{ticketId}/messages') { return 'CreateTicketMessageRequest' }
  if ($Path -eq '/tickets/{ticketId}/agent-runs') { return 'CreateAgentRunRequest' }
  if ($Method -eq 'POST' -and $Path -eq '/knowledge-bases') { return 'CreateKnowledgeBaseRequest' }
  if ($Method -eq 'POST' -and $Path -eq '/retrieval-queries') { return 'CreateRetrievalQueryRequest' }
  if ($Method -eq 'POST' -and $Path -eq '/connectors') { return 'CreateConnectorRequest' }
  if ($Method -eq 'POST' -and $Path -eq '/tool-executions') { return 'CreateToolExecutionRequest' }
  if ($Method -eq 'POST' -and $Path -eq '/search-queries') { return 'CreateSearchQueryRequest' }
  if ($Method -eq 'POST' -and $Path -eq '/exports') { return 'CreateExportRequest' }
  return 'CommandRequest'
}

function Response-Schema([string]$Method, [string]$Path) {
  if ($Method -eq 'GET' -and $Path -notmatch '\{[^}]+\}' -and $Path -notin @('/me','/tenant','/config/runtime','/health/live','/health/ready','/operations/health','/dashboard/summary','/dashboard/trends')) { return 'Page' }
  if ($Path -match '^/tickets(?:/\{ticketId\})?$') { return 'Ticket' }
  if ($Path -match '/messages') { return 'TicketMessage' }
  if ($Path -match '^/(?:agent-runs|tickets/\{ticketId\}/agent-runs)') { return 'AgentRun' }
  if ($Path -match '^/knowledge-bases') { return 'KnowledgeBase' }
  if ($Path -match '^/(documents|document-versions)') { return 'DocumentVersion' }
  if ($Path -match '^/connectors') { return 'Connector' }
  if ($Path -match '^/tool-executions') { return 'ToolExecution' }
  if ($Path -match '^/approvals') { return 'Approval' }
  if ($Path -match '^/audit-events') { return 'AuditEvent' }
  if ($Path -match '^/operations') { return 'Operation' }
  if ($Path -match '^/exports') { return 'Export' }
  return 'ResourceObject'
}

$endpoints = foreach ($line in Get-Content -Encoding utf8 $Prd) {
  if ($line -match '^\| (GET|POST|PATCH|PUT|DELETE) \| `([^`]+)` \| ([^|]+) \| ([^|]+) \|') {
    [pscustomobject]@{
      Method = $Matches[1]
      Path = $Matches[2]
      Summary = $Matches[3].Trim()
      Constraint = $Matches[4].Trim()
    }
  }
}

if ($endpoints.Count -ne 173) {
  throw "PRD 端点数量应为 173，实际为 $($endpoints.Count)"
}

$builder = [System.Text.StringBuilder]::new()
[void]$builder.AppendLine("openapi: 3.1.0")
[void]$builder.AppendLine("info:")
[void]$builder.AppendLine("  title: 智能工单与 RAG 工具编排平台 API")
[void]$builder.AppendLine("  version: 1.0.0")
[void]$builder.AppendLine("  description: |")
[void]$builder.AppendLine("    本规范由 PRD 资源契约生成，描述外部 HTTP 契约，不代表 Controller 或内部逻辑已经实现。")
[void]$builder.AppendLine("    除健康检查外，所有操作均固定在当前物理租户和已验证主体上下文中。")
[void]$builder.AppendLine("x-implementation-status: contract-only")
[void]$builder.AppendLine("servers:")
[void]$builder.AppendLine("  - url: /api/v1")
[void]$builder.AppendLine("security:")
[void]$builder.AppendLine("  - oidc: []")
[void]$builder.AppendLine("tags:")
foreach ($tag in @('Identity','Tickets','Agent','Knowledge','Connectors','Execution','Audit','Configuration','Health','Operations')) {
  [void]$builder.AppendLine("  - name: $tag")
}
[void]$builder.AppendLine("paths:")

foreach ($group in ($endpoints | Group-Object Path | Sort-Object Name)) {
  [void]$builder.AppendLine("  $($group.Name):")
  foreach ($endpoint in ($group.Group | Sort-Object Method)) {
    $method = $endpoint.Method.ToLowerInvariant()
    $operationId = Operation-Id $endpoint.Method $endpoint.Path
    $tag = Tag-For $endpoint.Path
    $status = Status-For $endpoint.Method $endpoint.Path
    $responseSchema = Response-Schema $endpoint.Method $endpoint.Path
    [void]$builder.AppendLine("    ${method}:")
    [void]$builder.AppendLine("      operationId: $operationId")
    [void]$builder.AppendLine("      tags: [$tag]")
    [void]$builder.AppendLine("      summary: $(Quote-Yaml $endpoint.Summary)")
    [void]$builder.AppendLine("      description: $(Quote-Yaml $endpoint.Constraint)")
    if ($endpoint.Path -in @('/health/live','/health/ready')) {
      [void]$builder.AppendLine("      security: []")
    }
    $pathParameters = [regex]::Matches($endpoint.Path, '\{([^}]+)\}')
    $needsIfMatch = $endpoint.Method -in @('PATCH','PUT')
    $needsIdempotency = $endpoint.Method -eq 'POST'
    $needsPagination = $endpoint.Method -eq 'GET' -and $endpoint.Path -notmatch '\{[^}]+\}' -and $endpoint.Path -notin @('/me','/tenant','/config/runtime','/health/live','/health/ready','/operations/health','/dashboard/summary','/dashboard/trends')
    if ($pathParameters.Count -gt 0 -or $needsIfMatch -or $needsIdempotency -or $needsPagination) {
      [void]$builder.AppendLine("      parameters:")
      foreach ($match in $pathParameters) {
        [void]$builder.AppendLine("        - `$ref: '#/components/parameters/$($match.Groups[1].Value)'")
      }
      if ($needsIfMatch) {
        [void]$builder.AppendLine("        - `$ref: '#/components/parameters/IfMatch'")
      }
      if ($needsIdempotency) {
        [void]$builder.AppendLine("        - `$ref: '#/components/parameters/IdempotencyKey'")
      }
      if ($needsPagination) {
        [void]$builder.AppendLine("        - `$ref: '#/components/parameters/PageSize'")
        [void]$builder.AppendLine("        - `$ref: '#/components/parameters/PageToken'")
        [void]$builder.AppendLine("        - `$ref: '#/components/parameters/Sort'")
      }
    }
    if ($endpoint.Method -in @('POST','PATCH','PUT')) {
      $requestSchema = Request-Schema $endpoint.Method $endpoint.Path
      [void]$builder.AppendLine("      requestBody:")
      if ($requestSchema -eq 'CommandRequest') {
        [void]$builder.AppendLine("        required: false")
      } else {
        [void]$builder.AppendLine("        required: true")
      }
      [void]$builder.AppendLine("        content:")
      [void]$builder.AppendLine("          application/json:")
      [void]$builder.AppendLine("            schema:")
      [void]$builder.AppendLine("              `$ref: '#/components/schemas/$requestSchema'")
    }
    [void]$builder.AppendLine("      responses:")
    [void]$builder.AppendLine("        '$status':")
    [void]$builder.AppendLine("          description: 请求已按契约处理")
    if ($status -ne '204') {
      [void]$builder.AppendLine("          content:")
      [void]$builder.AppendLine("            application/json:")
      [void]$builder.AppendLine("              schema:")
      if ($responseSchema -eq 'Page') {
        [void]$builder.AppendLine("                `$ref: '#/components/schemas/Page'")
      } else {
        [void]$builder.AppendLine("                type: object")
        [void]$builder.AppendLine("                required: [data]")
        [void]$builder.AppendLine("                properties:")
        [void]$builder.AppendLine("                  data:")
        [void]$builder.AppendLine("                    `$ref: '#/components/schemas/$responseSchema'")
      }
    }
    foreach ($errorStatus in @('400','401','403','404','409','412','422','428','429','500','503')) {
      [void]$builder.AppendLine("        '$errorStatus':")
      [void]$builder.AppendLine("          `$ref: '#/components/responses/ErrorResponse'")
    }
  }
}

$components = @'
components:
  securitySchemes:
    oidc:
      type: openIdConnect
      openIdConnectUrl: https://idp.example.com/.well-known/openid-configuration
  parameters:
    IfMatch: { name: If-Match, in: header, required: true, schema: { type: string }, description: 乐观锁版本 ETag }
    IdempotencyKey: { name: Idempotency-Key, in: header, required: true, schema: { type: string, minLength: 1, maxLength: 128 } }
    PageSize: { name: pageSize, in: query, required: false, schema: { type: integer, minimum: 1, maximum: 100, default: 20 } }
    PageToken: { name: pageToken, in: query, required: false, schema: { type: string } }
    Sort: { name: sort, in: query, required: false, schema: { type: string }, description: 端点白名单字段，前缀减号表示降序 }
    ticketId: { name: ticketId, in: path, required: true, schema: { $ref: '#/components/schemas/Uuid' } }
    attachmentId: { name: attachmentId, in: path, required: true, schema: { $ref: '#/components/schemas/Uuid' } }
    runId: { name: runId, in: path, required: true, schema: { $ref: '#/components/schemas/Uuid' } }
    knowledgeBaseId: { name: knowledgeBaseId, in: path, required: true, schema: { $ref: '#/components/schemas/Uuid' } }
    versionId: { name: versionId, in: path, required: true, schema: { $ref: '#/components/schemas/Uuid' } }
    documentId: { name: documentId, in: path, required: true, schema: { $ref: '#/components/schemas/Uuid' } }
    queryId: { name: queryId, in: path, required: true, schema: { $ref: '#/components/schemas/Uuid' } }
    citationId: { name: citationId, in: path, required: true, schema: { $ref: '#/components/schemas/Uuid' } }
    connectorId: { name: connectorId, in: path, required: true, schema: { $ref: '#/components/schemas/Uuid' } }
    testId: { name: testId, in: path, required: true, schema: { $ref: '#/components/schemas/Uuid' } }
    snapshotId: { name: snapshotId, in: path, required: true, schema: { $ref: '#/components/schemas/Uuid' } }
    candidateId: { name: candidateId, in: path, required: true, schema: { $ref: '#/components/schemas/Uuid' } }
    importId: { name: importId, in: path, required: true, schema: { $ref: '#/components/schemas/Uuid' } }
    toolId: { name: toolId, in: path, required: true, schema: { $ref: '#/components/schemas/Uuid' } }
    toolVersionId: { name: toolVersionId, in: path, required: true, schema: { $ref: '#/components/schemas/Uuid' } }
    executionId: { name: executionId, in: path, required: true, schema: { $ref: '#/components/schemas/Uuid' } }
    approvalId: { name: approvalId, in: path, required: true, schema: { $ref: '#/components/schemas/Uuid' } }
    eventId: { name: eventId, in: path, required: true, schema: { $ref: '#/components/schemas/Uuid' } }
    profileId: { name: profileId, in: path, required: true, schema: { $ref: '#/components/schemas/Uuid' } }
    promptVersionId: { name: promptVersionId, in: path, required: true, schema: { $ref: '#/components/schemas/Uuid' } }
    promptTestId: { name: promptTestId, in: path, required: true, schema: { $ref: '#/components/schemas/Uuid' } }
    uploadSessionId: { name: uploadSessionId, in: path, required: true, schema: { $ref: '#/components/schemas/Uuid' } }
    searchId: { name: searchId, in: path, required: true, schema: { $ref: '#/components/schemas/Uuid' } }
    operationId: { name: operationId, in: path, required: true, schema: { $ref: '#/components/schemas/Uuid' } }
    notificationId: { name: notificationId, in: path, required: true, schema: { $ref: '#/components/schemas/Uuid' } }
    roleId: { name: roleId, in: path, required: true, schema: { $ref: '#/components/schemas/Uuid' } }
    syncId: { name: syncId, in: path, required: true, schema: { $ref: '#/components/schemas/Uuid' } }
    groupId: { name: groupId, in: path, required: true, schema: { type: string } }
    mappingId: { name: mappingId, in: path, required: true, schema: { $ref: '#/components/schemas/Uuid' } }
    membershipId: { name: membershipId, in: path, required: true, schema: { $ref: '#/components/schemas/Uuid' } }
    teamId: { name: teamId, in: path, required: true, schema: { $ref: '#/components/schemas/Uuid' } }
    queueId: { name: queueId, in: path, required: true, schema: { $ref: '#/components/schemas/Uuid' } }
    section: { name: section, in: path, required: true, schema: { type: string, enum: [security, network, notification, data-policy] } }
    exportId: { name: exportId, in: path, required: true, schema: { $ref: '#/components/schemas/Uuid' } }
  responses:
    ErrorResponse:
      description: 统一领域错误
      content:
        application/json:
          schema:
            type: object
            required: [error]
            properties:
              error: { $ref: '#/components/schemas/Error' }
  schemas:
    Uuid: { type: string, format: uuid }
    Timestamp: { type: string, format: date-time }
    ResourceObject:
      type: object
      additionalProperties: true
      properties:
        id: { $ref: '#/components/schemas/Uuid' }
        tenantId: { $ref: '#/components/schemas/Uuid', readOnly: true }
        version: { type: integer, format: int64, minimum: 0 }
    Page:
      type: object
      required: [data, meta]
      properties:
        data: { type: array, items: { $ref: '#/components/schemas/ResourceObject' } }
        meta:
          type: object
          required: [page]
          properties:
            page:
              type: object
              required: [pageSize, hasMore]
              properties:
                pageSize: { type: integer, minimum: 0 }
                nextPageToken: { type: string }
                hasMore: { type: boolean }
                estimatedTotal: { type: integer, format: int64, minimum: 0 }
    CommandRequest:
      type: object
      additionalProperties: true
      description: 命令专用字段遵循对应 PRD 表；服务端拒绝未知敏感字段和请求体 tenantId 覆盖。
    Error:
      type: object
      required: [code, message, requestId, retryable]
      properties:
        code: { type: string }
        message: { type: string }
        requestId: { type: string }
        retryable: { type: boolean }
        details: { type: object, additionalProperties: true }
    TicketStatus:
      type: string
      enum: [OPEN, TRIAGING, WAITING_INFO, PLAN_READY, WAITING_APPROVAL, EXECUTING, VERIFYING, RESOLVED, FAILED, ESCALATED, REJECTED, CLOSED]
    TicketPriority: { type: string, enum: [LOW, MEDIUM, HIGH, URGENT] }
    CreateTicketRequest:
      type: object
      additionalProperties: false
      required: [title, description, priority]
      properties:
        title: { type: string, minLength: 1, maxLength: 200 }
        description: { type: string, minLength: 1, maxLength: 20000 }
        category: { type: string, maxLength: 200 }
        priority: { $ref: '#/components/schemas/TicketPriority' }
        assigneeId: { $ref: '#/components/schemas/Uuid' }
        queueId: { $ref: '#/components/schemas/Uuid' }
        teamId: { $ref: '#/components/schemas/Uuid' }
        labels: { type: array, uniqueItems: true, items: { type: string } }
        customFields: { type: object, additionalProperties: true }
        externalReferences: { type: array, items: { type: object, required: [type, value], properties: { type: { type: string }, value: { type: string }, displayValue: { type: string } } } }
    UpdateTicketRequest:
      type: object
      additionalProperties: false
      minProperties: 1
      properties:
        title: { type: string, minLength: 1, maxLength: 200 }
        description: { type: string, minLength: 1, maxLength: 20000 }
        category: { type: string, maxLength: 200 }
        priority: { $ref: '#/components/schemas/TicketPriority' }
        assigneeId: { $ref: '#/components/schemas/Uuid' }
        queueId: { $ref: '#/components/schemas/Uuid' }
        teamId: { $ref: '#/components/schemas/Uuid' }
        labels: { type: array, uniqueItems: true, items: { type: string } }
        customFields: { type: object, additionalProperties: true }
    TicketTransitionRequest:
      type: object
      additionalProperties: false
      required: [toStatus, reason]
      properties:
        toStatus: { $ref: '#/components/schemas/TicketStatus' }
        reason: { type: string, minLength: 1, maxLength: 2000 }
    Ticket:
      allOf:
        - $ref: '#/components/schemas/ResourceObject'
        - type: object
          required: [id, tenantId, number, title, description, status, priority, requesterId, version, createdAt, updatedAt]
          properties:
            number: { type: string }
            title: { type: string }
            description: { type: string }
            status: { $ref: '#/components/schemas/TicketStatus' }
            priority: { $ref: '#/components/schemas/TicketPriority' }
            requesterId: { $ref: '#/components/schemas/Uuid' }
            queueId: { $ref: '#/components/schemas/Uuid' }
            teamId: { $ref: '#/components/schemas/Uuid' }
            assigneeId: { $ref: '#/components/schemas/Uuid' }
            category: { type: string }
            labels: { type: array, items: { type: string } }
            customFields: { type: object, additionalProperties: true }
            createdAt: { $ref: '#/components/schemas/Timestamp' }
            updatedAt: { $ref: '#/components/schemas/Timestamp' }
            resolvedAt: { $ref: '#/components/schemas/Timestamp' }
            closedAt: { $ref: '#/components/schemas/Timestamp' }
    CreateTicketMessageRequest:
      type: object
      additionalProperties: false
      required: [messageType, visibility, content]
      properties:
        messageType: { type: string, enum: [USER_MESSAGE, STAFF_REPLY, INTERNAL_NOTE, AGENT_MESSAGE, SYSTEM_NOTICE] }
        visibility: { type: string, enum: [REQUESTER_VISIBLE, INTERNAL] }
        content: { type: string, minLength: 1, maxLength: 20000 }
        attachmentIds: { type: array, items: { $ref: '#/components/schemas/Uuid' } }
        replyToMessageId: { $ref: '#/components/schemas/Uuid' }
    TicketMessage:
      allOf:
        - $ref: '#/components/schemas/ResourceObject'
        - type: object
          properties:
            ticketId: { $ref: '#/components/schemas/Uuid' }
            sequence: { type: integer, format: int64, minimum: 1 }
            messageType: { type: string }
            visibility: { type: string }
            content: { type: string }
            createdAt: { $ref: '#/components/schemas/Timestamp' }
    CreateAgentRunRequest:
      type: object
      additionalProperties: false
      required: [trigger]
      properties:
        trigger: { type: string, enum: [USER_REQUEST, STAFF_REQUEST, AUTOMATION, RETRY] }
        knowledgeBaseIds: { type: array, maxItems: 20, items: { $ref: '#/components/schemas/Uuid' } }
        promptVersionId: { $ref: '#/components/schemas/Uuid' }
        messageId: { $ref: '#/components/schemas/Uuid' }
        maxActions: { type: integer, minimum: 1 }
    AgentRun:
      allOf:
        - $ref: '#/components/schemas/ResourceObject'
        - type: object
          properties:
            ticketId: { $ref: '#/components/schemas/Uuid' }
            status: { type: string, enum: [QUEUED, RUNNING, WAITING_INFO, WAITING_APPROVAL, CANCELLING, SUCCEEDED, FAILED, REJECTED, CANCELLED] }
            phase: { type: string }
            promptVersionId: { $ref: '#/components/schemas/Uuid' }
            toolCatalogSnapshotId: { $ref: '#/components/schemas/Uuid' }
            policySnapshotId: { $ref: '#/components/schemas/Uuid' }
    CreateKnowledgeBaseRequest:
      type: object
      additionalProperties: false
      required: [name]
      properties:
        name: { type: string, minLength: 1, maxLength: 200 }
        description: { type: string, maxLength: 4000 }
        accessPolicy: { type: object, additionalProperties: true }
    KnowledgeBase:
      allOf:
        - $ref: '#/components/schemas/ResourceObject'
        - type: object
          properties:
            name: { type: string }
            description: { type: string }
            status: { type: string, enum: [ACTIVE, DISABLED, DELETING] }
            accessPolicy: { type: object, additionalProperties: true }
            activeVersionId: { $ref: '#/components/schemas/Uuid' }
    DocumentVersion:
      allOf:
        - $ref: '#/components/schemas/ResourceObject'
        - type: object
          properties:
            documentId: { $ref: '#/components/schemas/Uuid' }
            versionNumber: { type: integer, format: int64, minimum: 1 }
            contentHash: { type: string }
            status: { type: string, enum: [RECEIVED, PROCESSING, READY, FAILED, DISABLED, RETIRED] }
            qualityReviewStatus: { type: string, enum: [NOT_REQUIRED, NEEDS_REVIEW, APPROVED, REJECTED] }
            indexCompatibilityStatus: { type: string, enum: [OK, REBUILD_REQUIRED] }
    CreateRetrievalQueryRequest:
      type: object
      additionalProperties: false
      required: [query, knowledgeBaseIds]
      properties:
        query: { type: string, minLength: 1, maxLength: 4000 }
        knowledgeBaseIds: { type: array, minItems: 1, maxItems: 20, items: { $ref: '#/components/schemas/Uuid' } }
        topK: { type: integer, minimum: 1, maximum: 50, default: 10 }
        minScore: { type: number }
        filters: { type: object, additionalProperties: true }
        rerank: { type: boolean, default: false }
    CreateConnectorRequest:
      type: object
      additionalProperties: false
      required: [name, type, authType]
      properties:
        name: { type: string, minLength: 1, maxLength: 100 }
        type: { type: string, enum: [MCP_STREAMABLE_HTTP, HTTP, GRPC] }
        baseUrl: { type: string, format: uri }
        allowedHosts: { type: array, uniqueItems: true, items: { type: string } }
        authType: { type: string, enum: [MTLS, OAUTH2_CLIENT_CREDENTIALS, JWT_ASSERTION, SERVICE_MESH, API_KEY_DEV_ONLY] }
        secretRef: { type: string, writeOnly: true }
        timeoutMs: { type: integer, minimum: 1 }
    Connector:
      allOf:
        - $ref: '#/components/schemas/ResourceObject'
        - type: object
          properties:
            name: { type: string }
            type: { type: string, enum: [MCP_STREAMABLE_HTTP, HTTP, GRPC] }
            status: { type: string, enum: [DRAFT, READY, ACTIVE, DISABLED, RETIRED] }
            healthStatus: { type: string, enum: [UNKNOWN, HEALTHY, DEGRADED, UNHEALTHY, DISABLED] }
            secretConfigured: { type: boolean, readOnly: true }
    CreateToolExecutionRequest:
      type: object
      additionalProperties: false
      required: [toolVersionId, ticketId, arguments, reason]
      properties:
        toolVersionId: { $ref: '#/components/schemas/Uuid' }
        ticketId: { $ref: '#/components/schemas/Uuid' }
        agentRunId: { $ref: '#/components/schemas/Uuid' }
        arguments: { type: object, additionalProperties: true }
        reason: { type: string, minLength: 1 }
        expectedEffect: { type: string }
    ToolExecution:
      allOf:
        - $ref: '#/components/schemas/ResourceObject'
        - type: object
          properties:
            toolVersionId: { $ref: '#/components/schemas/Uuid' }
            policyVersionId: { $ref: '#/components/schemas/Uuid' }
            status: { type: string, enum: [PENDING_POLICY, WAITING_APPROVAL, READY, EXECUTING, SUCCEEDED, FAILED, UNKNOWN, REJECTED, CANCELLED] }
            traceId: { type: string }
    Approval:
      allOf:
        - $ref: '#/components/schemas/ResourceObject'
        - type: object
          properties:
            executionId: { $ref: '#/components/schemas/Uuid' }
            externalApprovalId: { type: string }
            status: { type: string, enum: [SUBMITTING, PENDING, APPROVED, REJECTED, EXPIRED, CANCELLED, UNKNOWN, STALE] }
            argumentHash: { type: string }
            evidenceHash: { type: string }
    AuditEvent:
      allOf:
        - $ref: '#/components/schemas/ResourceObject'
        - type: object
          properties:
            occurredAt: { $ref: '#/components/schemas/Timestamp' }
            action: { type: string }
            objectType: { type: string }
            objectId: { $ref: '#/components/schemas/Uuid' }
            result: { type: string }
            traceId: { type: string }
            integrityHash: { type: string }
    Operation:
      allOf:
        - $ref: '#/components/schemas/ResourceObject'
        - type: object
          properties:
            type: { type: string }
            objectType: { type: string }
            objectId: { $ref: '#/components/schemas/Uuid' }
            status: { type: string, enum: [QUEUED, RUNNING, WAITING_INPUT, WAITING_APPROVAL, SUCCEEDED, FAILED, CANCELLED] }
            phase: { type: string }
            progressEvidence: { type: object, additionalProperties: true }
    CreateSearchQueryRequest:
      type: object
      additionalProperties: false
      required: [q, types]
      properties:
        q: { type: string, minLength: 1, maxLength: 4000 }
        types: { type: array, minItems: 1, items: { type: string } }
        pageToken: { type: string }
        filters: { type: object, additionalProperties: true }
    CreateExportRequest:
      type: object
      additionalProperties: false
      required: [exportType, scope, fields, purpose, timezone, format, watermarkPolicy]
      properties:
        exportType: { type: string }
        scope: { type: object, additionalProperties: true }
        filters: { type: object, additionalProperties: true }
        fields: { type: array, items: { type: string } }
        purpose: { type: string, minLength: 1 }
        timezone: { type: string }
        format: { type: string, enum: [CSV, XLSX, JSONL] }
        watermarkPolicy: { type: string }
    Export:
      allOf:
        - $ref: '#/components/schemas/Operation'
        - type: object
          properties:
            expiresAt: { $ref: '#/components/schemas/Timestamp' }
            downloadState: { type: string }
'@

[void]$builder.Append($components)
$outputPath = Join-Path (Get-Location) $Output
[System.IO.Directory]::CreateDirectory((Split-Path -Parent $outputPath)) | Out-Null
[System.IO.File]::WriteAllText($outputPath, $builder.ToString(), [System.Text.UTF8Encoding]::new($false))
Write-Host "已生成 $Output，包含 $($endpoints.Count) 个操作"
