OUTPUT_ARCH(riscv)
ENTRY(_start)

SECTIONS
{
    . = 0x00000000;
    .text : {
        *(.text._start)
        *(.text)
        *(.text.*)
    }
    /DISCARD/ : {
        *(.comment)
        *(.data)
        *(.bss)
        *(.rodata)
    }
}