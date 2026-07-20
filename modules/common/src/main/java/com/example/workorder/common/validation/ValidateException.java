package com.example.workorder.common.validation;

public class ValidateException extends RuntimeException {
    private ValidateException() {
        super();
    }

    private ValidateException(String message) {
        super(message);
    }

    private ValidateException(Throwable exThrowable) {
        super(exThrowable);
    }

    private ValidateException(String message, Throwable exThrowable) {
        super(message, exThrowable);
    }

    public static ValidateException newException(String field, Object should, Object real) {
        return new ValidateException(String.format("%s should be %s ,but is %s", field, should, real));
    }
}