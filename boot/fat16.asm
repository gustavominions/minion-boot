sector equ 0xc000

read_sector:
    pushad
    cmp eax,[INFO+boot.sectors]
    jae disk_error
    add eax,[INFO+boot.lba]
    jc disk_error
    mov [read_lba],eax
    mov byte [retries],3
.read:
    mov si,packet
    mov dword [si],0x00010010
    mov dword [si+4],sector
    mov eax,[read_lba]
    mov [si+8],eax
    mov dword [si+12],0
    mov dl,[INFO+boot.drive]
    mov ah,0x42
    bios 0x13
    jc .retry
    cmp word [packet+2],1
    je .done
.retry:
    dec byte [retries]
    jz disk_error
    mov dl,[INFO+boot.drive]
    xor ah,ah
    bios 0x13
    jmp .read
.done:
    popad
    ret

mount:
    mov si,0x7dbe
    mov cx,4
    xor bx,bx
.scan:
    cmp byte [si],0
    je .next
    cmp byte [si],0x80
    jne no_partition
    test bx,bx
    jnz no_partition
    mov bx,si
.next:
    add si,16
    loop .scan
    test bx,bx
    jz no_partition
    mov si,bx
    cmp byte [si+4],0x0e
    je .fat
    cmp byte [si+4],6
    je .fat
    cmp byte [si+4],4
    jne wrong_type
.fat:
    mov eax,[si+8]
    cmp eax,33
    jb no_partition
    mov [INFO+boot.lba],eax
    mov edx,[si+12]
    test edx,edx
    jz no_partition
    add eax,edx
    jc no_partition
    mov [INFO+boot.sectors],edx
    xor eax,eax
    call read_sector
    mov si,sector
    cmp word [si+510],0xaa55
    jne bad_bpb
    cmp word [si+11],512
    jne bad_bpb
    mov eax,[si+28]
    cmp eax,[INFO+boot.lba]
    jne bad_bpb
    movzx ecx,byte [si+13]
    jecxz .invalid
    lea eax,[ecx-1]
    test eax,ecx
    jnz bad_bpb
    mov [spc],ecx
    movzx eax,word [si+14]
    test eax,eax
    jz bad_bpb
    mov [fat],eax
    movzx ebx,word [si+22]
    movzx edx,byte [si+16]
    imul edx,ebx
    test edx,edx
    jnz .root
.invalid:
    jmp bad_bpb
.root:
    add eax,edx
    mov [root],eax
    movzx edx,word [si+17]
    test edx,edx
    jz bad_bpb
    mov [entries],dx
    add edx,15
    shr edx,4
    add edx,eax
    mov [first_data],edx
    movzx eax,word [si+19]
    test eax,eax
    jz .large
    cmp dword [si+32],0
    jne bad_bpb
    jmp .total
.large:
    mov eax,[si+32]
.total:
    cmp eax,[INFO+boot.sectors]
    ja bad_bpb
    sub eax,edx
    jbe bad_bpb
    xor edx,edx
    div ecx
    cmp eax,4085
    jb not_fat16
    cmp eax,65525
    jae not_fat16
    add eax,2
    shl ebx,8
    cmp eax,ebx
    ja bad_bpb
    mov [cluster_end],ax
    ret

load_file:
    mov eax,[root]
.block:
    call read_sector
    inc eax
    mov bx,sector
.search:
    cmp byte [bx],0
    je missing_file
    test byte [bx+11],0x18
    jnz .next
    mov di,bx
    mov si,filename
    mov cx,11
    repe cmpsb
    je .found
.next:
    dec word [entries]
    jz missing_file
    add bx,32
    cmp bx,sector+512
    jb .search
    jmp .block
.found:
    cmp word [bx+20],0
    jne bad_chain
    mov ebp,[bx+28]
    test ebp,ebp
    jz bad_chain
    cmp ebp,FILE_LIMIT
    ja too_large
    mov [INFO+boot.file_size],ebp
    movzx ebx,word [bx+26]
    mov dx,FILE_BASE >> 4
.cluster:
    cmp bx,2
    jb bad_chain
    cmp bx,[cluster_end]
    jae bad_chain
    cmp bx,0xfff0
    jae bad_chain
    mov ecx,[spc]
    lea eax,[ebx-2]
    imul eax,ecx
    add eax,[first_data]
.copy:
    call read_sector
    push cx
    mov cx,512
    cmp ebp,512
    jae .whole
    mov cx,bp
.whole:
    mov si,sector
    xor di,di
    mov es,dx
    rep movsb
    push ds
    pop es
    pop cx
    add dx,32
    inc eax
    sub ebp,512
    ja .more
    xor ebp,ebp
    jmp .link
.more:
    loop .copy
.link:
    mov eax,ebx
    shr eax,8
    add eax,[fat]
    call read_sector
    and bx,255
    shl bx,1
    movzx ebx,word [sector+bx]
    test ebp,ebp
    jnz .cluster
    cmp bx,0xfff8
    jb bad_chain
    ret

%macro failure 2
%1:
    mov esi,%%msg
    jmp fatal
%%msg db %2,0
%endmacro

failure no_partition,'E101 NO ACTIVE PARTITION'
failure wrong_type,'E102 NOT A FAT16 PARTITION'
failure disk_error,'E103 DISK READ FAILED'
failure bad_bpb,'E201 INVALID BPB'
failure not_fat16,'E202 NOT FAT16'
failure missing_file,'E203 KERNEL.ELF MISSING'
failure bad_chain,'E204 BAD CLUSTER CHAIN'
failure too_large,'E205 KERNEL TOO LARGE'

align 4
packet:
    times 16 db 0
read_lba dd 0
fat dd 0
root dd 0
first_data dd 0
spc dd 0
entries dw 0
cluster_end dw 0
retries db 0
filename db 'KERNEL  ELF'
