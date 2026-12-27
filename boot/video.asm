video:
    mov ax,0x13
    bios 0x10
    mov dx,0x3c8
    xor al,al
    out dx,al
    inc dx
    mov si,palette
    mov cx,palette_end-palette
    rep outsb
    mov word [INFO+boot.mode],0x13
    mov word [INFO+boot.width],320
    mov word [INFO+boot.height],200
    mov byte [INFO+boot.bpp],8
    mov dword [INFO+boot.vram],0xa0000
    mov dword [INFO+boot.pitch],320
    or byte [INFO+boot.flags],4
    xor ax,ax
    xor bx,bx
    mov cx,320
    mov dx,200
    xor bp,bp
    call fill_rect16
    mov bp,2
    mov bx,15
    mov ax,100
    call put_pixel16
    mov ax,219
    call put_pixel16
    push es
    push word 0xa000
    pop es
    mov si,art
    lodsb
    movzx bx,al
    imul ax,bx,5
    neg ax
    add ax,320
    shr ax,1
    mov di,ax
    lodsb
    movzx dx,al
    imul ax,dx,9
    neg ax
    add ax,200
    shr ax,1
    imul ax,320
    add di,ax
.row:
    push di
    mov cx,bx
.cell:
    lodsb
    call draw_glyph
    add di,5
    loop .cell
    pop di
    add di,9*320
    dec dx
    jnz .row
    pop es
    mov esi,title_text
    mov edi,12*320+112
    mov dl,1
    call text16
    mov esi,greeting
    mov edi,30*320+142
    mov dl,2
    call text16
    ret

draw_glyph:
    pusha
    mov si,dots
    mov cx,8
.dot:
    mov bx,[si]
    add si,2
    shr al,1
    jnc .blank
    mov word [es:bx+di],0x101
    mov word [es:bx+di+320],0x101
.blank:
    loop .dot
    popa
    ret

dots dw 0,640,1280,3,643,1283,1920,1923
palette db 2,4,9, 63,53,6, 19,49,63, 57,60,63, 63,20,16, 8,13,21
palette_end:
title_text db 'MINION BOOT V0.1',0
greeting db 'BELLO!',0
art incbin "build/minion.bin"
