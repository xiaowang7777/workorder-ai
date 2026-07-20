package com.example.workorder.common.validation.annotions;

import java.lang.annotation.ElementType;
import java.lang.annotation.Retention;
import java.lang.annotation.RetentionPolicy;
import java.lang.annotation.Target;

@Retention(RetentionPolicy.RUNTIME)
@Target(value = {ElementType.FIELD})
public @interface ValidateLong {
    long max() default Long.MIN_VALUE;
    long min() default Long.MIN_VALUE;
}
