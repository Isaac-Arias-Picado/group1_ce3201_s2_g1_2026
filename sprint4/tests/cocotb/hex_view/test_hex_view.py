import cocotb
from cocotb.triggers import Timer

DESPLAZAMIENTO_PALABRA = 2
BITS_INDICE = 18
PESO_ESTADO = 10000
ESTADO_MAXIMO = 10
ESTADO_MAXIMO_4_BITS = 15
PC_MAXIMO_IMEM = 2048 * 4 - 4
VALOR_DEL_FIRMWARE = 0x3FFC


async def aplicar(dut, show_cpu, hex_value=0, pc=0, estado=0):
    dut.show_cpu.value = show_cpu
    dut.hex_value.value = hex_value
    dut.pc.value = pc
    dut.state.value = estado
    await Timer(1, unit="ns")
    return int(dut.value.value)


def numero_mostrado(valor):
    return (valor >> DESPLAZAMIENTO_PALABRA) & ((1 << BITS_INDICE) - 1)


@cocotb.test()
async def test_sin_seleccion_pasa_el_registro_hex(dut):
    """Con SW[1] = 0 el valor del registro HEX llega intacto, sin importar PC y estado."""
    for valor in (0, 4, VALOR_DEL_FIRMWARE, 0xFFFFFFFF):
        salida = await aplicar(dut, 0, hex_value=valor, pc=0x1234, estado=7)
        assert salida == valor, f"0x{valor:X} -> 0x{salida:X}"


@cocotb.test()
async def test_seleccion_muestra_estado_y_pc_en_decimal(dut):
    """Con SW[1] = 1 los dos digitos altos son el estado y los cuatro bajos el PC en bytes."""
    for estado in range(ESTADO_MAXIMO + 1):
        for pc in (0, 4, 0x28, 0x94, PC_MAXIMO_IMEM):
            salida = await aplicar(dut, 1, hex_value=0xFFFFFFFF, pc=pc, estado=estado)
            texto = str(numero_mostrado(salida)).zfill(6)
            assert texto == f"{estado:02d}{pc:04d}", f"estado {estado}, pc {pc}: {texto}"


@cocotb.test()
async def test_bits_altos_del_pc_se_ignoran(dut):
    """Solo cuentan los bits de direccion de la RAM de instrucciones."""
    base = await aplicar(dut, 1, pc=0x94, estado=3)
    alto = await aplicar(dut, 1, pc=0x94 | (1 << 20), estado=3)
    assert alto == base


@cocotb.test()
async def test_el_numero_cabe_en_los_seis_digitos(dut):
    """El mayor numero posible (estado de 4 bits, PC maximo) no desborda los 18 bits de hex_display."""
    salida = await aplicar(dut, 1, pc=PC_MAXIMO_IMEM, estado=ESTADO_MAXIMO_4_BITS)
    assert numero_mostrado(salida) == ESTADO_MAXIMO_4_BITS * PESO_ESTADO + PC_MAXIMO_IMEM
    assert numero_mostrado(salida) < (1 << BITS_INDICE)
