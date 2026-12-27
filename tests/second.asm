bits 16
org 0x600
    cli
    xor ax,ax
    mov ss,ax
    mov sp,0x7000
    mov ds,ax
    mov es,ax
    cld
    mov si,0x7c00
    mov di,0x600
    mov cx,256
    rep movsw
    jmp 0:load
load:
    sti
    mov dl,0x81
    mov si,dap
    mov ah,0x42
    int 0x13
    jc .stop
    mov dl,0x81
    jmp 0:0x7c00
.stop:
    cli
    hlt
    jmp .stop

align 4
dap:
    dw 16,1,0x7c00,0
    dq 0
times 510-($-$$) db 0
dw 0xaa55
