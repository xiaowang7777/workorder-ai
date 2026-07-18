package com.example.workorder.architecture;

import org.junit.jupiter.api.Test;
import org.junit.jupiter.api.io.TempDir;

import java.io.IOException;
import java.nio.charset.StandardCharsets;
import java.nio.file.Files;
import java.nio.file.Path;
import java.util.List;
import java.util.Properties;
import java.util.concurrent.TimeUnit;
import java.util.regex.Pattern;

import static org.assertj.core.api.Assertions.assertThat;

class TenantDeploymentTemplateTest {

  private static final String TENANT_A_ID = "018f47a0-3f4a-7b21-9d4c-111111111111";
  private static final String TENANT_B_ID = "018f47a0-3f4a-7b21-9d4c-222222222222";
  private static final Pattern PLAINTEXT_SECRET = Pattern.compile(
      "(?im)^[ \\t]*(POSTGRES_PASSWORD|REDIS_PASSWORD|MINIO_ROOT_USER|MINIO_ROOT_PASSWORD)"
          + "[ \\t]*[:=][ \\t]*(?![/$<])\\S+");
  private static final Pattern BUSINESS_KNOWLEDGE_SEED = Pattern.compile(
      "(?is)\\b(?:insert\\s+into|copy)\\s+(?:[\\w\".]+\\.)?"
          + "(?:knowledge|document|chunk|embedding|vector)[\\w\"]*");

  @TempDir
  Path tempDirectory;

  @Test
  void generatesTwoTenantsWithoutSharedDataPlaneResources() throws Exception {
    var tenantA = tempDirectory.resolve("tenant-a.env");
    var tenantB = tempDirectory.resolve("tenant-b.env");

    var tenantAResult = generate("tenant-a", TENANT_A_ID, 18081, tenantA);
    var tenantBResult = generate("tenant-b", TENANT_B_ID, 18082, tenantB);

    assertThat(tenantAResult.exitCode()).as(tenantAResult.output()).isZero();
    assertThat(tenantBResult.exitCode()).as(tenantBResult.output()).isZero();

    var tenantAProperties = load(tenantA);
    var tenantBProperties = load(tenantB);
    assertThat(tenantAProperties)
        .containsEntry("TENANT_ID", TENANT_A_ID)
        .containsEntry("TENANT_SLUG", "tenant-a")
        .containsEntry("COMPOSE_PROJECT_NAME", "workorder-tenant-a")
        .containsEntry("POSTGRES_IMAGE", "pgvector/pgvector:0.8.2-pg17-bookworm")
        .containsEntry("REDIS_IMAGE", "redis:7.4.9-alpine3.21")
        .containsEntry("MINIO_IMAGE", "quay.io/minio/minio:RELEASE.2025-09-06T17-38-46Z");
    assertThat(tenantBProperties)
        .containsEntry("TENANT_ID", TENANT_B_ID)
        .containsEntry("TENANT_SLUG", "tenant-b")
        .containsEntry("COMPOSE_PROJECT_NAME", "workorder-tenant-b");

    // 物理隔离不能只依赖 tenant_id 过滤，因此这些资源标识和 Secret 引用必须逐租户不同。
    var isolatedKeys = List.of(
        "COMPOSE_PROJECT_NAME",
        "API_PORT",
        "OBJECT_STORAGE_BUCKET",
        "QUEUE_NAMESPACE",
        "POSTGRES_PASSWORD_FILE",
        "REDIS_PASSWORD_FILE",
        "OBJECT_STORAGE_ACCESS_KEY_FILE",
        "OBJECT_STORAGE_SECRET_KEY_FILE");
    for (var key : isolatedKeys) {
      assertThat(tenantAProperties.getProperty(key))
          .as("%s 不得被两个租户复用", key)
          .isNotBlank()
          .isNotEqualTo(tenantBProperties.getProperty(key));
    }
  }

  @Test
  void rejectsUnsafeTenantIdentityBeforeCreatingArtifact() throws Exception {
    var invalidSlugOutput = tempDirectory.resolve("invalid-slug.env");
    var invalidSlug = generate("Tenant/A", TENANT_A_ID, 18081, invalidSlugOutput);

    assertThat(invalidSlug.exitCode()).isNotZero();
    assertThat(invalidSlug.output()).contains("tenant slug");
    assertThat(invalidSlugOutput).doesNotExist();

    var invalidIdOutput = tempDirectory.resolve("invalid-id.env");
    var invalidId = generate("tenant-a", "not-a-uuid", 18081, invalidIdOutput);

    assertThat(invalidId.exitCode()).isNotZero();
    assertThat(invalidId.output()).contains("tenant id");
    assertThat(invalidIdOutput).doesNotExist();
  }

  @Test
  void rejectsUnsafePortAndSecretReferenceBeforeCreatingArtifact() throws Exception {
    var belowMinimumPortOutput = tempDirectory.resolve("below-minimum-port.env");
    var belowMinimumPort = generate("tenant-a", TENANT_A_ID, 1023, belowMinimumPortOutput);

    assertThat(belowMinimumPort.exitCode()).isNotZero();
    assertThat(belowMinimumPort.output()).contains("api port");
    assertThat(belowMinimumPortOutput).doesNotExist();

    var aboveMaximumPortOutput = tempDirectory.resolve("above-maximum-port.env");
    var aboveMaximumPort = generate("tenant-a", TENANT_A_ID, 65536, aboveMaximumPortOutput);

    assertThat(aboveMaximumPort.exitCode()).isNotZero();
    assertThat(aboveMaximumPort.output()).contains("api port");
    assertThat(aboveMaximumPortOutput).doesNotExist();

    var unsafeSecretPathOutput = tempDirectory.resolve("unsafe-secret-path.env");
    var unsafeSecretPath = generate(
        "tenant-a",
        TENANT_A_ID,
        18081,
        tempDirectory.resolve("secret directory"),
        unsafeSecretPathOutput);

    assertThat(unsafeSecretPath.exitCode()).isNotZero();
    assertThat(unsafeSecretPath.output()).contains("secret dir");
    assertThat(unsafeSecretPathOutput).doesNotExist();
  }

  @Test
  void acceptsSlugBoundariesAndRegeneratesTheSameArtifact() throws Exception {
    var minimumSlugOutput = tempDirectory.resolve("minimum.env");
    var minimumFirst = generate("abc", TENANT_A_ID, 1024, minimumSlugOutput);
    assertThat(minimumFirst.exitCode()).as(minimumFirst.output()).isZero();
    var firstContent = Files.readString(minimumSlugOutput);

    var minimumSecond = generate("abc", TENANT_A_ID, 1024, minimumSlugOutput);
    assertThat(minimumSecond.exitCode()).as(minimumSecond.output()).isZero();
    assertThat(Files.readString(minimumSlugOutput)).isEqualTo(firstContent);

    var maximumSlug = "a" + "b".repeat(30) + "c";
    var maximum = generate(
        maximumSlug,
        TENANT_B_ID,
        65535,
        tempDirectory.resolve("maximum.env"));
    assertThat(maximum.exitCode()).as(maximum.output()).isZero();
  }

  @Test
  void keepsTenantDefenseInDepthAndPlaintextSecretsOutOfDeploymentArtifacts() throws IOException {
    var compose = Files.readString(repositoryRoot().resolve("deploy/compose/compose.yaml"));
    var dockerfile = Files.readString(repositoryRoot().resolve("deploy/compose/Dockerfile"));

    assertThat(compose)
        .contains("WORKORDER_TENANT_ID: ${TENANT_ID:?")
        .contains("WORKORDER_TENANT_SLUG: ${TENANT_SLUG:?")
        .contains("WORKORDER_DATABASE_URL: jdbc:postgresql://postgres:5432/")
        .contains("POSTGRES_PASSWORD_FILE: /run/secrets/postgres_password")
        .contains("WORKORDER_QUEUE_REDIS_URI: redis://redis:6379")
        .contains("WORKORDER_QUEUE_NAMESPACE: ${QUEUE_NAMESPACE:?")
        .contains("WORKORDER_OBJECT_STORAGE_BUCKET: ${OBJECT_STORAGE_BUCKET:?")
        .contains("MINIO_ROOT_USER_FILE: /run/secrets/object_storage_access_key")
        .contains("file: ${POSTGRES_PASSWORD_FILE:?")
        .contains("file: ${OBJECT_STORAGE_SECRET_KEY_FILE:?")
        .contains("object-storage-init:")
        .contains("condition: service_completed_successfully")
        .contains("mc mb --ignore-existing")
        .contains("internal: true")
        .contains("127.0.0.1:${API_PORT:?")
        .doesNotContain("POSTGRES_PASSWORD:")
        .doesNotContain("MINIO_ROOT_PASSWORD:")
        .doesNotContain("external: true")
        .doesNotContain("9000:9000")
        .doesNotContain("5432:5432")
        .doesNotContain("6379:6379");

    // 运行镜像必须固定版本并降权，避免本地参考模板成为供应链漂移或 root 容器的入口。
    assertThat(dockerfile)
        .contains("FROM eclipse-temurin:17.0.19_10-jre-jammy AS runtime-base")
        .contains("USER workorder")
        .doesNotContain(":latest");

    try (var paths = Files.walk(repositoryRoot().resolve("deploy"))) {
      var artifacts = paths.filter(Files::isRegularFile).toList();
      for (var artifact : artifacts) {
        var content = Files.readString(artifact);
        assertThat(PLAINTEXT_SECRET.matcher(content).find())
            .as("部署制品不得包含明文 Secret: %s", artifact)
            .isFalse();
        assertThat(artifact.getFileName().toString())
            .as("部署制品不得预置业务知识数据: %s", artifact)
            .doesNotEndWith(".pdf");
        assertThat(BUSINESS_KNOWLEDGE_SEED.matcher(content).find())
            .as("部署制品不得写入业务知识种子: %s", artifact)
            .isFalse();
      }
    }
  }

  private CommandResult generate(String slug, String tenantId, int apiPort, Path output)
      throws Exception {
    var secretDirectory = tempDirectory.resolve("secrets").resolve(slug.replace('/', '-'));
    return generate(slug, tenantId, apiPort, secretDirectory, output);
  }

  private CommandResult generate(
      String slug,
      String tenantId,
      int apiPort,
      Path secretDirectory,
      Path output) throws Exception {
    var script = repositoryRoot().resolve("deploy/compose/bin/generate-tenant-env.sh");
    var process = new ProcessBuilder(
        "bash",
        script.toString(),
        "--tenant-slug", slug,
        "--tenant-id", tenantId,
        "--api-port", Integer.toString(apiPort),
        "--secret-dir", secretDirectory.toString(),
        "--output", output.toString())
        .redirectErrorStream(true)
        .start();
    var completed = process.waitFor(5, TimeUnit.SECONDS);
    if (!completed) {
      process.destroyForcibly();
      throw new IllegalStateException("租户部署配置生成超时");
    }
    var outputText = new String(process.getInputStream().readAllBytes(), StandardCharsets.UTF_8);
    return new CommandResult(process.exitValue(), outputText);
  }

  private static Properties load(Path path) throws IOException {
    var properties = new Properties();
    try (var reader = Files.newBufferedReader(path, StandardCharsets.UTF_8)) {
      properties.load(reader);
    }
    return properties;
  }

  private static Path repositoryRoot() {
    var candidate = Path.of("").toAbsolutePath().normalize();
    while (candidate != null) {
      if (Files.isRegularFile(candidate.resolve("mvnw"))
          && Files.isDirectory(candidate.resolve("prd"))) {
        return candidate;
      }
      candidate = candidate.getParent();
    }
    throw new IllegalStateException("无法定位仓库根目录");
  }

  private record CommandResult(int exitCode, String output) {
  }
}
