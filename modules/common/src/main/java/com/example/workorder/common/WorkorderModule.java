package com.example.workorder.common;

import java.lang.annotation.ElementType;
import java.lang.annotation.Retention;
import java.lang.annotation.RetentionPolicy;
import java.lang.annotation.Target;

/**
 * 声明后端模块的稳定名称。
 *
 * <p>显式标识用于让架构测试和后续模块治理依赖稳定契约，而不是从目录名称或构建工具细节推断边界。</p>
 */
@Target(ElementType.PACKAGE)
@Retention(RetentionPolicy.RUNTIME)
public @interface WorkorderModule {

  String value();
}
