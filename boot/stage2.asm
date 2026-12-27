bits 16
org 0x8000
%include "include/bootinfo.inc"

    jmp 0:start
    db 'MNB2'

%macro bios 1
    push ds
    push es
    int %1
    pop es
    pop ds
    cld
%endmacro

start:
    cli
    xor ax,ax
    mov ss,ax
    mov sp,0x7000
    mov ds,ax
    mov es,ax
    cld
    mov di,INFO
    mov cx,boot_size/2
    rep stosw
    mov [INFO+boot.drive],dl
    mov byte [INFO+boot.method],1
    mov dword [INFO+boot.magic],MAGIC
    mov word [INFO+boot.version],1
    mov word [INFO+boot.size],boot_size
    sti

    call video
    mov bp,PENDING
    mov ax,92
.track:
    mov bx,44
    mov cx,16
    mov dx,1
    call fill_rect16
    add ax,20
    cmp ax,232
    jb .track
    mov esi,banner
    call status
    call memory_map
    call detect_cpu
    mov esi,memory_ok
    cmp dword [INFO+boot.cpuid],0
    jne .identified
    mov esi,no_cpuid
    mov dl,WARN
    call report16
    jmp .disk
.identified:
    call status
.disk:
    call mount
    mov esi,fat_ok
    call status
    call load_file
    mov esi,file_ok
    call status
    call enable_a20
    mov esi,a20_ok
    call status

    cli
    mov al,0xff
    out 0x21,al
    out 0xa1,al
    lgdt [gdtr]
    mov eax,cr0
    or al,1
    mov cr0,eax
    jmp 8:protected

PENDING equ 5
RUNNING equ 2
OK equ 3
WARN equ 1
ERROR equ 4
progress dw 92
no_cpuid db 'MEMORY MAP OK / NO CPUID',0
banner db 'BIOS EDD + STAGE 2 OK',0
memory_ok db 'MEMORY MAP OK',0
fat_ok db 'FAT16 READY',0
file_ok db 'KERNEL.ELF READ',0
a20_ok db 'A20 ENABLED',0

%include "boot/video.asm"
%include "boot/memory.asm"
%include "boot/fat16.asm"
%include "include/text.inc"

align 8
gdt:
    dq 0,0x00cf9a000000ffff,0x00cf92000000ffff
gdtr:
    dw $-gdt-1
    dd gdt
idt:
%rep 256
    dw fault,8,0x8e00,0
%endrep
idtr:
    dw $-idt-1
    dd idt

bits 32
protected:
    mov ax,16
    mov ds,ax
    mov es,ax
    mov fs,ax
    mov gs,ax
    mov ss,ax
    mov esp,[stack_top]
    cld
    lidt [idtr]
    mov esi,pm_ok
    call status32
    call load_elf
    mov esi,elf_ok
    call status32
    mov ebx,INFO
    mov eax,MAGIC
    mov dword [esp],returned
    jmp [ebx+boot.entry]

fault:
    mov esi,exception
    jmp stop
returned:
    mov esi,unexpected
stop:
    cli
    cld
    mov ax,16
    mov ds,ax
    mov es,ax
    mov ss,ax
    mov esp,[stack_top]
    jmp fatal32

pm_ok db 'PROTECTED MODE',0
elf_ok db 'KERNEL LOADED',0
exception db 'E601 CPU EXCEPTION',0
unexpected db 'E602 KERNEL RETURNED',0

%include "boot/elf32.asm"
%include "include/text.inc"
