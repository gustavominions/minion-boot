%imacro int 1
%if %1 = 0x13
    %ifdef NO_EDD
        stc
    %elifdef SHORT_READ
        cmp ah,0x42
        jne %%pass
        cmp word [si+2],1
        jbe %%pass
        dec word [si+2]
        clc
        jmp %%done
    %%pass:
        int 0x13
    %%done:
    %elifdef TRACE_READS
        cmp ah,0x42
        jne %%pass
        push ax
        mov al,'#'
        out 0xe9,al
        mov ax,[si+6]
        and ax,0xfff
        shr ax,5
        add ax,[si+2]
        cmp ax,128
        pop ax
        ja %%fail
        cmp word [si+2],32
        ja %%fail
    %%pass:
        int 0x13
        jmp %%done
    %%fail:
        stc
    %%done:
    %elifdef RETRY
        cmp ah,0x42
        jne %%pass
        cmp byte [retries],3
        jne %%pass
        mov dword [si+8],-1
        mov word [si+2],0
        stc
        jmp %%done
    %%pass:
        int 0x13
    %%done:
    %elifdef CLOBBER
        int 0x13
        push word 0x1234
        pop ds
        push word 0x4321
        pop es
        std
    %else
        int 0x13
        %ifdef A20_OFF
            pushf
            pushad
            mov ax,0x2400
            int 0x15
            popad
            popf
        %endif
    %endif
%elif %1 = 0x15
    cmp eax,0xe820
    jne %%bios
    %ifdef DUPLICATE
        %define RESERVE 0x200000
    %endif
    %ifdef RESERVE
        test ebx,ebx
        jnz %%resume
        mov dword [di],RESERVE
        mov dword [di+4],0
        mov dword [di+8],4096
        mov dword [di+12],0
        %ifdef DUPLICATE
            mov dword [di+16],1
        %else
            mov dword [di+16],2
        %endif
        mov ebx,-1
        mov eax,edx
        clc
        jmp %%done
    %%resume:
        cmp ebx,-1
        jne %%query
        xor ebx,ebx
    %%query:
    %endif
    int 0x15
    jc %%done
    %ifdef MAP20
        mov ecx,20
        mov dword [di+20],0
    %elifdef MAP24
        mov ecx,24
        mov dword [di+20],1
    %elifdef MAP_WRAP
        mov dword [di],-2048
        mov dword [di+4],-1
        mov dword [di+8],4096
    %elifdef MAP_LOOP
        xor ebx,ebx
        inc ebx
    %elifdef LOW_EBDA
        mov word [0x40e],0x9400
    %elifdef NO_STACK
        mov word [0x40e],0x8200
    %elifdef NO_RAM
        mov dword [di+16],2
    %endif
    clc
    jmp %%done
%%bios:
    %ifndef STUCK_A20
        int 0x15
    %endif
%%done:
%else
    int %1
%endif
%endmacro

%ifdef NO_CPUID
%imacro popfd 0
    add sp,4
%endmacro
%endif

%ifdef STUCK_A20
%imacro out 2
    %ifidni %1,0x92
        and al,0xfc
    %endif
    out %1,%2
%endmacro
%endif

%ifdef DIRTY_BSS
%imacro lidt 1
    lidt %1
    mov edi,0x100000
    mov ecx,0x8000
    mov al,0xa5
    rep stosb
%endmacro
%endif

%ifdef VGA
%macro edges 3
    xor ax,ax
    xor bx,bx
    mov cx,320
    mov dx,200
    xor bp,bp
    call %1
    mov bp,1
    call %2
    mov ax,319
    call %2
    mov bx,199
    call %2
    xor ax,ax
    call %2
    mov bp,2
    mov ax,318
    mov bx,198
    mov cx,2
    mov dx,2
    call %1
    mov bp,4
    inc cx
    call %1
    dec cx
    inc dx
    call %1
    mov ax,320
    xor bx,bx
    call %2
    mov bx,200
    xor ax,ax
    call %2
    mov edi,-1
    mov esi,banner
    call %3
    mov al,'V'
    out 0xe9,al
    mov al,'G'
    out 0xe9,al
    mov al,'A'
    out 0xe9,al
    cli
    hlt
%endmacro
%if VGA = 16
%imacro lgdt 1
    edges fill_rect16,put_pixel16,text16
%endmacro
%else
%imacro lidt 1
    edges fill_rect32,put_pixel32,text32
%endmacro
%endif
%endif
