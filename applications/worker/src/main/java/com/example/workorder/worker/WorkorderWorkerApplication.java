package com.example.workorder.worker;

import org.springframework.boot.WebApplicationType;
import org.springframework.boot.autoconfigure.SpringBootApplication;
import org.springframework.boot.builder.SpringApplicationBuilder;
import org.springframework.context.ConfigurableApplicationContext;

@SpringBootApplication(scanBasePackages = "com.example.workorder")
public class WorkorderWorkerApplication {

  public static void main(String[] args) {
    start(args);
  }

  static ConfigurableApplicationContext start(String... args) {
    return new SpringApplicationBuilder(WorkorderWorkerApplication.class)
        // 即使未来误引入 Web Starter，Worker 也不能悄然暴露 HTTP 服务或占用 API 端口。
        .web(WebApplicationType.NONE)
        .run(args);
  }
}
