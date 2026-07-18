package com.example.workorder.api;

import org.junit.jupiter.api.Test;

import static org.assertj.core.api.Assertions.assertThat;
import static org.assertj.core.api.Assertions.assertThatCode;

class WorkorderApiApplicationTest {

  @Test
  void startsWithoutModelOrConnectorConfiguration() {
    try (var context = WorkorderApiApplication.start(
        "--spring.main.web-application-type=none",
        "--spring.main.banner-mode=off")) {
      assertThat(context.isActive()).isTrue();
      assertThat(context.getEnvironment().containsProperty("workorder.model.endpoint")).isFalse();
      assertThat(context.getEnvironment().containsProperty("workorder.connector.endpoint")).isFalse();
    }
  }

  @Test
  void commandLineEntrypointStartsWithoutExternalConfiguration() {
    assertThatCode(() -> WorkorderApiApplication.main(new String[]{
        "--spring.main.web-application-type=none",
        "--spring.main.keep-alive=false",
        "--spring.main.banner-mode=off"}))
        .doesNotThrowAnyException();
  }
}
