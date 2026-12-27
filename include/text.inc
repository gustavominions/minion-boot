%if __BITS__ = 16
    %define print_text text16
    %define font font16
    %define vga 0
%else
    %define print_text text32
    %define font font32
    %define vga 0xa0000
%endif

%if __BITS__ = 16
    %define rect fill_rect16
    %define pixel put_pixel16
    %define report report16
%else
    %define rect fill_rect32
    %define pixel put_pixel32
    %define report report32
%endif

pixel:
    mov cx,1
    mov dx,1
rect:
    pushad
    cmp ax,320
    jae .done
    cmp bx,200
    jae .done
    mov di,320
    sub di,ax
    cmp cx,di
    ja .done
    mov di,200
    sub di,bx
    cmp dx,di
    ja .done
    test dx,dx
    jz .done
    movzx edi,bx
    imul edi,320
    movzx eax,ax
    add edi,eax
    add edi,vga
    mov ax,bp
    movzx ecx,cx
%if __BITS__ = 16
    push es
    push word 0xa000
    pop es
%endif
.row:
    push edi
    push ecx
    rep stosb
    pop ecx
    pop edi
    add edi,320
    dec dx
    jnz .row
%if __BITS__ = 16
    pop es
%endif
.done:
    popad
    ret

%ifndef KERNEL
%if __BITS__ = 16
fatal:
%else
fatal32:
%endif
    cli
    mov dl,ERROR
    call report
.stop:
    hlt
    jmp .stop

%if __BITS__ = 16
status:
%else
status32:
%endif
    mov dl,OK
report:
    pushad
    movzx bp,dl
    mov ax,[progress]
    mov bx,44
    mov cx,16
    mov dx,1
    call rect
    cmp bp,ERROR
    je .clear
    cmp ax,212
    jae .clear
    add ax,20
    mov [progress],ax
    mov bp,RUNNING
    call rect
.clear:
    mov ax,16
    mov bx,169
    mov cx,288
    mov dx,7
    xor bp,bp
    call rect
    popad
    mov edi,169*320+16
%endif

print_text:
    pushad
%if __BITS__ = 16
    push es
    push word 0xa000
    pop es
%endif
    cmp edi,194*320
    jae .end
    mov eax,edi
    mov bl,dl
    xor edx,edx
    mov ecx,320
    div ecx
    mov ebp,edi
    sub ebp,edx
    add ebp,320
.char:
    mov al,[esi]
    inc esi
    test al,al
    jz .end
    out 0xe9,al
    lea ecx,[edi+6]
    cmp ecx,ebp
    ja .end
    cmp al,'a'
    jb .upper
    cmp al,'z'
    ja .upper
    sub al,32
.upper:
    sub al,32
    cmp al,58
    jbe .index
    xor al,al
.index:
    movzx eax,al
    lea eax,[eax*4+eax+font]
    mov ecx,6
.col:
    xor dh,dh
    cmp ecx,1
    je .space
    mov dh,[eax]
.space:
    push edi
    mov dl,7
.pixel:
    shr dh,1
    mov bh,0
    jnc .draw
    mov bh,bl
.draw:
    mov [es:edi+vga],bh
    add edi,320
    dec dl
    jnz .pixel
    pop edi
    inc edi
    inc eax
    dec ecx
    jnz .col
    jmp .char
.end:
    mov al,10
    out 0xe9,al
%if __BITS__ = 16
    pop es
%endif
    popad
    ret

font:
    db 0,0,0,0,0, 0,0,95,0,0
    times 9*5 db 0
    db 8,8,62,8,8, 0,64,32,0,0, 8,8,8,8,8, 0,96,96,0,0, 64,32,16,8,4
    db 62,81,73,69,62, 0,66,127,64,0, 98,81,73,73,70, 34,65,73,73,54
    db 24,20,18,127,16, 39,69,69,69,57, 62,73,73,73,48, 1,97,17,9,7
    db 54,73,73,73,54, 6,73,73,73,62, 0,54,54,0,0
    times 6*5 db 0
    db 126,9,9,9,126, 127,73,73,73,54, 62,65,65,65,34, 127,65,65,34,28
    db 127,73,73,73,65, 127,9,9,9,1, 62,65,73,73,122, 127,8,8,8,127
    db 0,65,127,65,0, 32,64,65,63,1, 127,8,20,34,65, 127,64,64,64,64
    db 127,2,12,2,127, 127,4,8,16,127, 62,65,65,65,62, 127,9,9,9,6
    db 62,65,81,33,94, 127,9,25,41,70, 38,73,73,73,50, 1,1,127,1,1
    db 63,64,64,64,63, 31,32,64,32,31, 127,32,24,32,127, 99,20,8,20,99
    db 3,4,120,4,3, 97,81,73,69,67
%undef print_text
%undef font
%undef vga
%undef rect
%undef pixel
%undef report
