# firmware.s — RV32I · CE-3201 Proyecto Final · Avance 2
# Etapa A: limpiar 256 contadores del histograma
# Etapa B: recorrer img_size píxeles y contar por intensidad
# Etapa C: binarizar con THRESHOLD y escribir en IMG_OUT
# Al final: escribir STATUS.done = 1 (bit 1)

    .section .text
    .globl   _start
    .type    _start, @function
    .align   2                       # 4-byte alignment

_start:
    li   x5,  0x10000               # IMG_IN base    (expande a lui x5, 0x10)
    li   x6,  0x20000               # IMG_OUT base   (expande a lui x6, 0x20)
    li   x7,  0x30000               # HIST base      (expande a lui x7, 0x30)
    li   x8,  0x50000               # CTRL base      (expande a lui x8, 0x50)
    li   x17, 0x40000               # LEDR base      (expande a lui x17, 0x40)

    lw   x9,  0x10(x8)              # x9  = img_size       (MMIO 0x50010)
    lw   x10, 0x0C(x8)              # x10 = threshold      (MMIO 0x5000C)
    slli x12, x9, 2                 # x12 = img_size * 4   (byte limit)

    # ETAPA A: limpiar histograma
    addi x11, x0, 0                 # i = 0
    addi x16, x0, 1024              # límite = 1024 bytes
stage_a_loop:
    add  x13, x7, x11               # addr = HIST + i
    sw   x0,  0(x13)                # HIST[i/4] = 0
    addi x11, x11, 4                # i += 4
    blt  x11, x16, stage_a_loop

    # ETAPA B: histograma
    addi x11, x0, 0                 # i = 0
stage_b_loop:
    sw   x11, 4(x17)                # HEX = i (byte offset)
    add  x13, x5, x11               # addr = IMG_IN + i
    lw   x14, 0(x13)                # pixel = IMG_IN[i]   (0..255)
    slli x15, x14, 2                # x15 = pixel * 4
    add  x15, x7, x15               # addr = HIST + pixel*4
    lw   x16, 0(x15)                # old = HIST[pixel]
    addi x16, x16, 1                # old + 1
    sw   x16, 0(x15)                # HIST[pixel] = old + 1
    addi x11, x11, 4                # i += 4
    blt  x11, x12, stage_b_loop

    # ETAPA C: binarizar
    addi x11, x0, 0                 # i = 0
stage_c_loop:
    add  x13, x5, x11               # addr = IMG_IN + i
    lw   x14, 0(x13)                # pixel
    addi x15, x0, 0                 # out = 0 (por defecto)
    blt  x14, x10, stage_c_store    # if pixel < threshold: saltar
    addi x15, x0, 255               # out = 255
stage_c_store:
    add  x13, x6, x11               # addr = IMG_OUT + i
    sw   x15, 0(x13)                # IMG_OUT[i] = out
    addi x11, x11, 4                # i += 4
    blt  x11, x12, stage_c_loop

    # CIERRE: STATUS.done = 1 (bit 1)
    addi x16, x0, 2                 # bit 1
    sw   x16, 0x04(x8)              # STATUS = 2

    # HALT (HW baja cpu_run)
stage_halt:
    jal  x0, stage_halt             # bucle infinito seguro

    .size _start, . - _start