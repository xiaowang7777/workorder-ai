package com.example.workorder.common.domain;

import java.util.UUID;

public final class DomainTypes {

  private DomainTypes() {
  }

  /**
   * 只保存已验证主体的稳定引用，避免把 OIDC Token 或可变身份声明带入领域事实。
   */
  public record ActorRef(UUID actorId, String actorType, String displayName) {
  }

  /**
   * 统一使用类型加不透明 ID 表达跨领域引用，避免领域模块为了展示信息形成反向依赖。
   */
  public record ObjectRef(String objectType, UUID objectId) {
  }

  /**
   * 页码范围必须随引用固化，否则文档重新解析后无法重建历史回答的证据位置。
   */
  public record PageRange(int startPage, int endPage) {
  }

  /**
   * 失败信息只保留稳定错误码和安全摘要，防止第三方原始响应或 Secret 进入领域事实。
   */
  public record Failure(String code, String summary, boolean retryable) {
  }
}
