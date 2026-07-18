/**
 * 跨模块共享的最小契约、错误语义与上下文类型。
 *
 * <p>该模块不能反向依赖任何业务模块，避免共享层演变为绕过领域边界的聚合入口。</p>
 */
@WorkorderModule("common")
package com.example.workorder.common;
