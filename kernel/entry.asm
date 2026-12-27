bits 32
%define KERNEL
%include "include/bootinfo.inc"

global _start
section .text.entry progbits alloc exec nowrite
_start:
    cli
    cld
    cmp eax,MAGIC
    jne .invalid
    cmp ebx,INFO
    jne .invalid
    cmp [ebx+boot.magic],eax
    jne .invalid
    cmp word [ebx+boot.version],1
    jne .invalid
    cmp word [ebx+boot.size],boot_size
    jne .invalid
    cmp dword [boot_ptr],0
    jne .invalid
    mov [boot_ptr],ebx
    mov esp,stack_top

    mov edi,entry_hex
    mov eax,[ebx+boot.entry]
    mov ecx,8
    call hex
    mov edi,file_bytes
    mov eax,[ebx+boot.file_size]
    call decimal
    mov edi,drive_hex
    movzx eax,byte [ebx+boot.drive]
    mov ecx,2
    call hex
    mov edi,count_hex
    movzx eax,word [ebx+boot.count]
    mov ecx,2
    call hex
    cmp dword [ebx+boot.cpuid],0
    je .screen
    lea esi,[ebx+boot.vendor]
    mov edi,vendor
    mov ecx,12
    rep movsb
.screen:
    mov esi,[ebx+boot.map]
    movzx ecx,word [ebx+boot.count]
    xor eax,eax
.sum:
    cmp dword [esi+16],1
    jne .next
    cmp dword [esi+4],0
    jne .next
    mov edx,[esi+8]
    add edx,[esi]
    jc .limit
    cmp dword [esi+12],0
    je .add
.limit:
    xor edx,edx
.add:
    sub edx,[esi]
    shr edx,10
    add eax,edx
.next:
    add esi,24
    loop .sum
    mov edi,ram_kib
    call decimal
    mov esi,cpu_line
    mov edi,30*320+55
    mov dl,2
    call text32
    mov esi,details
    mov edi,151*320+67
    mov dl,3
    call text32
    mov ax,16
    mov bx,169
    mov cx,288
    mov dx,7
    xor bp,bp
    call fill_rect32
    mov esi,memory_line
    mov edi,164*320+91
    mov dl,2
    call text32
    mov esi,running
    mov edi,182*320+97
    mov dl,1
    call text32
.halt:
    hlt
    jmp .halt
.invalid:
    mov esi,invalid
    mov edi,182*320+97
    mov dl,4
    call text32
    jmp .halt

decimal:
    mov ecx,10
    add edi,7
.digit:
    xor edx,edx
    div ecx
    add dl,'0'
    mov [edi],dl
    dec edi
    test eax,eax
    jnz .digit
    ret

hex:
    lea edi,[edi+ecx-1]
.digit:
    mov edx,eax
    and edx,15
    mov dl,[digits+edx]
    mov [edi],dl
    dec edi
    shr eax,4
    loop .digit
    ret

%include "include/text.inc"

section .rodata
digits db '0123456789ABCDEF'
running db 'MINION KERNEL RUNNING',0
invalid db 'INVALID BOOT INFO',0

section .data
cpu_line db 'CPU '
vendor db 'UNKNOWN     '
    db '   E820 '
count_hex db '00'
    db '  DISK '
drive_hex db '00',0
details db 'ENTRY '
entry_hex db '00000000'
    db '   BYTES '
file_bytes db '        ',0
memory_line db 'USABLE '
ram_kib db '         KIB RAM',0

section .bss
boot_ptr resd 1
alignb 16
resb 16384
stack_top:
