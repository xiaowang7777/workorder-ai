package com.example.workorder.architecture;

import com.example.workorder.common.WorkorderModule;
import org.junit.jupiter.api.Test;

import java.util.Map;

import static org.assertj.core.api.Assertions.assertThat;

class ModuleDeclarationTest {

  @Test
  void everyBackendModuleDeclaresAStableName() throws ClassNotFoundException {
    var expectedModules = Map.of(
        "common", "common",
        "ticket", "ticket",
        "knowledge", "knowledge",
        "model", "model",
        "agent", "agent",
        "connector", "connector",
        "execution", "execution",
        "security", "security",
        "config", "config");

    for (var expectedModule : expectedModules.entrySet()) {
      var packageInfo = Class.forName(
          "com.example.workorder." + expectedModule.getKey() + ".package-info");
      var declaration = packageInfo.getPackage().getAnnotation(WorkorderModule.class);

      assertThat(declaration)
          .as("模块 %s 必须显式声明边界", expectedModule.getKey())
          .isNotNull();
      assertThat(declaration.value()).isEqualTo(expectedModule.getValue());
    }
  }
}
