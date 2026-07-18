# syntax=docker/dockerfile:1.7

FROM eclipse-temurin:17.0.19_10-jdk-jammy AS build
WORKDIR /workspace

COPY . .
RUN ./mvnw -B -ntp -DskipTests -pl applications/api,applications/worker -am package

FROM eclipse-temurin:17.0.19_10-jre-jammy AS runtime-base

RUN groupadd --gid 10001 workorder \
    && useradd --uid 10001 --gid workorder --no-create-home --shell /usr/sbin/nologin workorder \
    && mkdir -p /opt/workorder \
    && chown workorder:workorder /opt/workorder

WORKDIR /opt/workorder
USER workorder

FROM runtime-base AS api-runtime
COPY --from=build --chown=workorder:workorder \
  /workspace/applications/api/target/workorder-api-0.1.0-SNAPSHOT-exec.jar app.jar
EXPOSE 8080
ENTRYPOINT ["java", "-XX:MaxRAMPercentage=75.0", "-jar", "/opt/workorder/app.jar"]

FROM runtime-base AS worker-runtime
COPY --from=build --chown=workorder:workorder \
  /workspace/applications/worker/target/workorder-worker-0.1.0-SNAPSHOT-exec.jar app.jar
ENTRYPOINT ["java", "-XX:MaxRAMPercentage=75.0", "-jar", "/opt/workorder/app.jar"]
