%include "boot/usable.inc"

load_elf:
    mov ebx,FILE_BASE
    mov ecx,[INFO+boot.file_size]
    cmp ecx,52
    jb bad_header
    cmp dword [ebx],0x464c457f
    jne bad_header
    cmp word [ebx+4],0x0101
    jne unsupported
    cmp byte [ebx+6],1
    jne bad_header
    cmp dword [ebx+16],0x30002
    jne unsupported
    cmp dword [ebx+20],1
    jne bad_header
    cmp dword [ebx+40],0x00200034
    jne bad_header
    movzx eax,word [ebx+44]
    dec eax
    cmp eax,15
    ja bad_phdr
    inc eax
    shl eax,5
    mov esi,[ebx+28]
    cmp esi,52
    jb bad_phdr
    add eax,esi
    jc bad_phdr
    cmp eax,ecx
    ja bad_phdr
    add esi,ebx
    add eax,ebx
    mov ebp,eax
    mov edi,esi
    mov dword [INFO+boot.low],-1

.check:
    cmp dword [esi],0
    je .next
    cmp dword [esi],1
    jne unsupported
    mov eax,[esi+16]
    cmp eax,[esi+20]
    ja bad_phdr
    add eax,[esi+4]
    jc bad_phdr
    cmp eax,ecx
    ja bad_phdr
    mov eax,[esi+12]
    cmp eax,[esi+8]
    jne unsupported
    cmp eax,0x100000
    jb bad_ram
    mov edx,[esi+28]
    test edx,edx
    jz .range
    dec edx
    lea ebx,[edx+1]
    test edx,ebx
    jnz bad_phdr
    mov ebx,[esi+4]
    xor ebx,eax
    test ebx,edx
    jnz bad_phdr
.range:
    mov edx,[esi+20]
    add edx,eax
    jc bad_ram
    cmp edx,eax
    je bad_ram
    call usable32
    jc bad_ram
    mov ebx,edi
.previous:
    cmp ebx,esi
    je .bounds
    cmp dword [ebx],0
    je .skip
    cmp [ebx+12],edx
    jae .skip
    push edx
    mov edx,[ebx+12]
    add edx,[ebx+20]
    cmp eax,edx
    pop edx
    jb overlap
.skip:
    add ebx,32
    jmp .previous
.bounds:
    cmp [INFO+boot.low],eax
    jbe .high
    mov [INFO+boot.low],eax
.high:
    cmp [INFO+boot.high],edx
    jae .entry
    mov [INFO+boot.high],edx
.entry:
    test byte [esi+24],1
    jz .next
    mov ebx,[FILE_BASE+24]
    cmp ebx,eax
    jb .next
    add eax,[esi+16]
    cmp ebx,eax
    jae .next
    mov [INFO+boot.entry],ebx
.next:
    add esi,32
    cmp esi,ebp
    jb .check
    cmp dword [INFO+boot.entry],0
    je bad_entry

    mov ebx,edi
.copy:
    cmp dword [ebx],0
    je .advance
    mov esi,[ebx+4]
    add esi,FILE_BASE
    mov edi,[ebx+12]
    mov ecx,[ebx+16]
    rep movsb
    mov ecx,[ebx+20]
    sub ecx,[ebx+16]
    xor eax,eax
    rep stosb
.advance:
    add ebx,32
    cmp ebx,ebp
    jb .copy
    ret

%macro elf_error 2
%1:
    mov esi,%%msg
    jmp fatal32
%%msg db %2,0
%endmacro

elf_error bad_header,'E501 INVALID ELF HEADER'
elf_error unsupported,'E502 NEED STATIC I386 ELF'
elf_error bad_phdr,'E503 INVALID PROGRAM HEADER'
elf_error bad_ram,'E504 SEGMENT OUTSIDE RAM'
elf_error overlap,'E505 SEGMENT OVERLAP'
elf_error bad_entry,'E506 INVALID ENTRY POINT'
