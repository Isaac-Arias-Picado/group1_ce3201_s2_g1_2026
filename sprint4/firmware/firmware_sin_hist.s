# firmware_sin_hist.s - RV32I, CE-3201 Proyecto Final
# Variante de firmware.s sin las etapas de histograma, para observar en paso a paso
# el procesamiento de pixeles desde las primeras instrucciones.
# Recorre img_size pixeles: binariza con THRESHOLD, escribe IMG_OUT y muestra en HEX
# el desplazamiento en bytes del pixel en curso. No modifica la region del histograma.
# Al final: escribir STATUS.done = 1 (bit 1)

    .section .text
    .globl   _start
    .type    _start, @function
    .align   2                       # 4-byte alignment

_start:
    li   x5,  0x10000               # IMG_IN base
    li   x6,  0x20000               # IMG_OUT base
    li   x8,  0x50000               # CTRL base
    li   x17, 0x40000               # LEDR base

    lw   x9,  0x10(x8)              # x9  = img_size       (MMIO 0x50010)
    lw   x10, 0x0C(x8)              # x10 = threshold      (MMIO 0x5000C)
    slli x12, x9, 2                 # x12 = img_size * 4   (byte limit)

    # Binarizacion
    addi x11, x0, 0                 # i = 0
pixel_loop:
    sw   x11, 4(x17)                # HEX = i (byte offset)
    add  x13, x5, x11               # addr = IMG_IN + i
    lw   x14, 0(x13)                # pixel
    addi x15, x0, 0                 # out = 0 (por defecto)
    blt  x14, x10, pixel_store      # if pixel < threshold: saltar
    addi x15, x0, 255               # out = 255
pixel_store:
    add  x13, x6, x11               # addr = IMG_OUT + i
    sw   x15, 0(x13)                # IMG_OUT[i] = out
    addi x11, x11, 4                # i += 4
    blt  x11, x12, pixel_loop

    # CIERRE: STATUS.done = 1 (bit 1)
    addi x16, x0, 2                 # bit 1
    sw   x16, 0x04(x8)              # STATUS = 2

    # HALT (HW baja cpu_run)
stage_halt:
    jal  x0, stage_halt             # bucle infinito seguro

    .size _start, . - _start
