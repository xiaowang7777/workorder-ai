package com.example.workorder.worker;

import org.junit.jupiter.api.Test;

import static org.assertj.core.api.Assertions.assertThat;
import static org.assertj.core.api.Assertions.assertThatCode;

class WorkorderWorkerApplicationTest {

  @Test
  void startsWithoutModelOrConnectorConfiguration() {
    try (var context = WorkorderWorkerApplication.start("--spring.main.banner-mode=off")) {
      assertThat(context.isActive()).isTrue();
      assertThat(context.getEnvironment().getProperty("spring.main.web-application-type"))
          .isEqualTo("none");
      assertThat(context.getEnvironment().getProperty("spring.main.keep-alive", Boolean.class))
          .isTrue();
      assertThat(context.getEnvironment().containsProperty("workorder.model.endpoint")).isFalse();
      assertThat(context.getEnvironment().containsProperty("workorder.connector.endpoint")).isFalse();
    }
  }

  @Test
  void commandLineEntrypointStartsWithoutExternalConfiguration() {
    assertThatCode(() -> WorkorderWorkerApplication.main(new String[]{
        "--spring.main.keep-alive=false",
        "--spring.main.banner-mode=off"}))
        .doesNotThrowAnyException();
  }
}
