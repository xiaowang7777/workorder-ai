package com.example.workorder.common.error;

public class ErrorCode {

    private final String message;
    private final int code;

    private ErrorCode(int code,String message){
        this.code = code;
        this.message = message;
    }

    public String getMessage(){
        return this.message;
    }

    public int getCode(){
        return this.code;
    }

    public static final ErrorCode ErrorCodeVALIDATION_FAILED = new ErrorCode(400, "field error");

    // todo 补充其它错误码
    
}
