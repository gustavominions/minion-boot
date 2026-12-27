%if __BITS__ = 16
usable:
%else
usable32:
%endif
    pushad
    mov esi,MAP
    movzx ecx,word [INFO+boot.count]
    xor ebp,ebp
    jecxz .bad
.next:
    cmp dword [esi+4],0
    jne .skip
    mov ebx,[esi]
    cmp ebx,edx
    jae .skip
    mov edi,[esi+8]
    add edi,ebx
    jc .above
    cmp dword [esi+12],0
    jne .above
    cmp edi,eax
    jbe .skip
    cmp dword [esi+16],1
    jne .bad
    cmp edi,edx
    jb .skip
.above:
    cmp dword [esi+16],1
    jne .bad
    cmp ebx,eax
    ja .skip
    inc ebp
.skip:
    add esi,24
    dec ecx
    jnz .next
    cmp ebp,1
    popad
    ret
.bad:
    popad
    stc
    ret
