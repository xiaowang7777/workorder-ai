package com.example.workorder.architecture;

import com.tngtech.archunit.junit.AnalyzeClasses;
import com.tngtech.archunit.junit.ArchTest;
import com.tngtech.archunit.lang.ArchRule;

import static com.tngtech.archunit.library.dependencies.SlicesRuleDefinition.slices;
import static com.tngtech.archunit.lang.syntax.ArchRuleDefinition.noClasses;

@AnalyzeClasses(packages = "com.example.workorder")
class ModuleBoundaryTest {

  private static final String[] DOMAIN_PACKAGES = {
      "..ticket..",
      "..knowledge..",
      "..model..",
      "..agent..",
      "..connector..",
      "..execution..",
      "..security.."
  };

  @ArchTest
  static final ArchRule domainModulesDoNotDependOnApplicationOrWiringPackages = noClasses()
      .that().resideInAnyPackage(DOMAIN_PACKAGES)
      .should().dependOnClassesThat().resideInAnyPackage("..api..", "..worker..", "..config..");

  @ArchTest
  static final ArchRule apiDoesNotDependOnWorker = noClasses()
      .that().resideInAPackage("..api..")
      .should().dependOnClassesThat().resideInAPackage("..worker..");

  @ArchTest
  static final ArchRule workerDoesNotDependOnApi = noClasses()
      .that().resideInAPackage("..worker..")
      .should().dependOnClassesThat().resideInAPackage("..api..");

  @ArchTest
  static final ArchRule moduleDependenciesRemainAcyclic = slices()
      // 包级循环会让模块化单体逐步退化为不可拆分的大泥球，因此从工程基线开始即持续阻断。
      .matching("com.example.workorder.(*)..")
      .should().beFreeOfCycles();
}
