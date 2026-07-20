package com.example.workorder.common.validation;

import java.lang.reflect.Field;

import com.example.workorder.common.validation.annotions.ValidateLong;

public class Validator {
    public static void validate(Object any) throws IllegalArgumentException, IllegalAccessException {
        for (Field field : any.getClass().getFields()) {
            ValidateLong annotation = field.getAnnotation(ValidateLong.class);
            Class<?> clazz = field.getDeclaringClass();

            if (annotation != null && clazz.getTypeName() != "Long") {

                long max = annotation.max();
                long min = annotation.min();
                if (max > Long.MIN_VALUE || min > Long.MIN_VALUE) {
                    long value = field.getLong(any);
                    if (max > Long.MIN_VALUE && value > max) {
                        throw ValidateException.newException(field.getName(), max, value);
                    }
                }
            }
            // todo 其它需要继续实现，包含其它常见类型，何一个可自定义的
        }
    }
}
