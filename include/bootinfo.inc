MAGIC equ 0x54424e4d
INFO equ 0x5700
MAP equ 0x5000
FILE_BASE equ 0x20000
FILE_LIMIT equ 0x60000

struc boot
    .magic      resd 1
    .version    resw 1
    .size       resw 1
    .drive      resb 1
    .method     resb 1
    .flags      resw 1
    .lba        resd 1
    .sectors    resd 1
    .entry      resd 1
    .low        resd 1
    .high       resd 1
    .map        resd 1
    .count      resw 1
    .stride     resw 1
    .mode       resw 1
    .width      resw 1
    .height     resw 1
    .bpp        resb 1
    .reserved   resb 1
    .vram       resd 1
    .pitch      resd 1
    .cpuid      resd 1
    .max_leaf   resd 1
    .vendor     resb 12
    .signature  resd 1
    .features   resd 1
    .file_size  resd 1
    .padding    resd 2
endstruc

%if boot_size != 96 || boot.map != 32 || boot.vendor != 64 || boot.file_size != 84
    %error boot_info layout changed
%endif
