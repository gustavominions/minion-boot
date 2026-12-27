OUTPUT_FORMAT(elf32-i386)
OUTPUT_ARCH(i386)
ENTRY(_start)

PHDRS
{
    text PT_LOAD FLAGS(5);
    data PT_LOAD FLAGS(6);
}

SECTIONS
{
    . = 0x00100000;

    .text ALIGN(0x1000) : {
        KEEP(*(.text.entry))
        *(.text*)
    } :text

    .rodata ALIGN(0x1000) : {
        *(.rodata*)
    } :text

    .data ALIGN(0x1000) : {
        *(.data*)
    } :data

    .bss ALIGN(0x1000) (NOLOAD) : {
        __bss_start = .;
        *(COMMON)
        *(.bss*)
        __bss_end = .;
    } :data

    __kernel_end = .;
}
