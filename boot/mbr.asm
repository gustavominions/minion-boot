bits 16
cpu 8086
org 0x7c00
    jmp 0:start
start:
    cli
    xor ax,ax
    mov ss,ax
    mov sp,0x7000
    mov ds,ax
    mov es,ax
    cld
    mov [drive],dl
    pushf
    pop cx
    mov ax,cx
    and ax,0x0fff
    push ax
    popf
    pushf
    pop ax
    test ax,0xf000
    jnz old_cpu
    mov ax,cx
    or ax,0x7000
    push ax
    popf
    pushf
    pop ax
    push cx
    popf
    test ax,0x7000
    jnz ready
old_cpu:
    mov si,cpu_msg
    jmp fail

cpu 386
ready:
    sti

    mov bx,0x55aa
    mov ah,0x41
    call disk
    jc no_edd
    cmp bx,0xaa55
    jne no_edd
    test cl,1
    jz no_edd

.read:
    mov si,dap
    mov dword [si],0x00200010
    mov dword [si+4],0x8000
    mov dword [si+8],1
    mov dword [si+12],0
    mov dl,[drive]
    mov ah,0x42
    call disk
    jc .retry
    cmp word [dap+2],32
    je .loaded
.retry:
    dec byte [tries]
    jz disk_error
    mov dl,[drive]
    xor ah,ah
    call disk
    jmp .read
.loaded:
    cmp byte [0x8000],0xea
    jne missing
    cmp dword [0x8001],0x8009
    jne missing
    cmp dword [0x8005],'MNB2'
    jne missing
    mov si,0x8000
    mov cx,16384
    xor eax,eax
    xor ebx,ebx
.sum:
    lodsb
    add ebx,eax
    loop .sum
    cmp ebx,[stage_sum]
    jne missing
    mov dl,[drive]
    jmp 0:0x8000

disk:
    push ds
    push es
    int 0x13
    pop es
    pop ds
    cld
    ret

no_edd:
    mov si,edd_msg
    jmp fail
disk_error:
    mov si,read_msg
    jmp fail
missing:
    mov si,stage_msg
fail:
    lodsb
    test al,al
    jz .stop
    out 0xe9,al
    mov ah,0x0e
    mov bx,7
    int 0x10
    jmp fail
.stop:
    cli
    hlt
    jmp .stop

drive db 0
tries db 3
cpu_msg db 'E401 NEED 386',10,0
edd_msg db 'E001 NO EDD',10,0
read_msg db 'E002 DISK READ',10,0
stage_msg db 'S1-E03 BAD STAGE 2',10,0
align 4
dap:
    times 16 db 0

times 436-($-$$) db 0
stage_sum dd 0
dd 0
dw 0
times 64 db 0
dw 0xaa55
