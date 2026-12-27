memory_map:
    xor ebx,ebx
    mov di,MAP
    mov dword [INFO+boot.map],MAP
    mov word [INFO+boot.stride],24
.next:
    inc byte [calls]
    cmp byte [calls],64
    ja .full
    mov dword [di+20],1
    mov eax,0xe820
    mov edx,0x534d4150
    mov ecx,24
    push di
    bios 0x15
    pop di
    jc .bad
    cmp eax,0x534d4150
    jne .bad
    cmp ecx,24
    je .extended
    cmp ecx,20
    jne .bad
    mov dword [di+20],1
.extended:
    mov si,[INFO+boot.count]
    mov [sizes+si],cl
    test byte [di+20],1
    jz .skip
    mov eax,[di+8]
    or eax,[di+12]
    jz .skip
    mov eax,[di]
    mov edx,[di+4]
    add eax,[di+8]
    adc edx,[di+12]
    jc .bad
    inc word [INFO+boot.count]
    add di,24
.skip:
    test ebx,ebx
    jnz .next

    mov eax,MAP
    mov edx,0xc200
    call usable
    jc .bad
    mov eax,FILE_BASE
    mov edx,FILE_BASE+FILE_LIMIT
    call usable
    jc .bad
    movzx ecx,word [0x40e]
    shl ecx,4
    test ecx,ecx
    jnz .stack
    mov ecx,0xa0000
.stack:
    mov edx,0x9e004
.try:
    lea eax,[edx-0x4004]
    cmp eax,FILE_BASE+FILE_LIMIT
    jb .bad
    cmp edx,ecx
    ja .lower
    call usable
    jnc .found
.lower:
    sub edx,0x1000
    jmp .try
.found:
    sub edx,4
    mov [stack_top],edx
    or byte [INFO+boot.flags],2
    ret
.bad:
    mov esi,map_error
    jmp fatal
.full:
    mov esi,map_full
    jmp fatal

stack_top dd 0
calls db 0
sizes times 64 db 0
map_error db 'E301 NO USABLE MEMORY MAP',0
map_full db 'E302 MEMORY MAP TOO LONG',0

%include "boot/usable.inc"

detect_cpu:
    pushfd
    pop eax
    mov ecx,eax
    xor eax,1<<21
    push eax
    popfd
    pushfd
    pop eax
    push ecx
    popfd
    xor eax,ecx
    test eax,1<<21
    jz .done
    or byte [INFO+boot.flags],1
    inc dword [INFO+boot.cpuid]
    xor eax,eax
    cpuid
    mov [INFO+boot.max_leaf],eax
    mov [INFO+boot.vendor],ebx
    mov [INFO+boot.vendor+4],edx
    mov [INFO+boot.vendor+8],ecx
    test eax,eax
    jz .done
    mov eax,1
    cpuid
    mov [INFO+boot.signature],eax
    mov [INFO+boot.features],edx
.done:
    ret

enable_a20:
    call a20_test
    jne .on
    mov ax,0x2401
    bios 0x15
    call a20_test
    jne .on
    in al,0x92
    and al,0xfe
    or al,2
    out 0x92,al
    call a20_test
    jne .on
    mov esi,a20_error
    jmp fatal
.on:
    or byte [INFO+boot.flags],8
    ret

a20_test:
    cli
    push es
    mov ax,0xffff
    mov es,ax
    mov al,[probe]
    mov ah,[es:probe+16]
    not ah
    mov [probe],ah
    cmp [es:probe+16],ah
    mov [probe],al
    pop es
    sti
    ret

probe db 0
a20_error db 'E402 A20 DISABLED',0
