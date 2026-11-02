import cocotb
from cocotb.triggers import Timer

# Operaciones de la ALU
ADD  = 0b0000
SUB  = 0b0001
AND  = 0b0010
OR   = 0b0011
XOR  = 0b0100
SLL  = 0b0101
SRL  = 0b0110
SRA  = 0b0111
SLT  = 0b1000
SLTU = 0b1001

# Máscaras de bits para las banderas (según el orden del struct)
FLAG_ZERO     = 0b1000
FLAG_NEGATIVE = 0b0100
FLAG_CARRY    = 0b0010
FLAG_OVERFLOW = 0b0001

async def evaluate_alu(dut, a, b, op):
    """Función auxiliar para aplicar valores y esperar la respuesta combinacional."""
    dut.src_a.value = a
    dut.src_b.value = b
    dut.op.value = op
    await Timer(1, unit="ns") 

def get_flags(dut):
    """Obtiene el valor entero del vector de banderas."""
    return int(dut.flags.value)

@cocotb.test()
async def test_add_sub(dut):
    """Prueba ADD, SUB, Carry y Overflow."""
    # ADD normal
    await evaluate_alu(dut, 10, 5, ADD)
    assert dut.result.value == 15
    flags = get_flags(dut)
    assert (flags & FLAG_ZERO) == 0
    assert (flags & FLAG_NEGATIVE) == 0
    assert (flags & FLAG_CARRY) == 0
    assert (flags & FLAG_OVERFLOW) == 0

    # ADD con Overflow (positivo + positivo = negativo)
    await evaluate_alu(dut, 0x7FFFFFFF, 1, ADD)
    assert dut.result.value == 0x80000000
    flags = get_flags(dut)
    assert (flags & FLAG_OVERFLOW) != 0
    assert (flags & FLAG_NEGATIVE) != 0

    # ADD con Carry (sin signo)
    await evaluate_alu(dut, 0xFFFFFFFF, 1, ADD)
    assert dut.result.value == 0
    flags = get_flags(dut)
    assert (flags & FLAG_CARRY) != 0
    assert (flags & FLAG_ZERO) != 0

    # SUB normal
    await evaluate_alu(dut, 10, 3, SUB)
    assert dut.result.value == 7
    assert (get_flags(dut) & FLAG_ZERO) == 0

    # SUB con Overflow (negativo - positivo = positivo)
    await evaluate_alu(dut, 0x80000000, 1, SUB)
    assert dut.result.value == 0x7FFFFFFF
    assert (get_flags(dut) & FLAG_OVERFLOW) != 0

@cocotb.test()
async def test_logic(dut):
    """Prueba AND, OR, XOR."""
    await evaluate_alu(dut, 0xF0F0F0F0, 0x0F0F0F0F, AND)
    assert dut.result.value == 0

    await evaluate_alu(dut, 0xF0F0F0F0, 0x0F0F0F0F, OR)
    assert dut.result.value == 0xFFFFFFFF
    assert (get_flags(dut) & FLAG_NEGATIVE) != 0

    await evaluate_alu(dut, 0xFFFF0000, 0x00FFFF00, XOR)
    assert dut.result.value == 0xFF00FF00

@cocotb.test()
async def test_shifts(dut):
    """Prueba SLL, SRL, SRA."""
    # Shift Left Logical (0x1 << 4 = 0x10)
    await evaluate_alu(dut, 1, 4, SLL)
    assert dut.result.value == 16

    # Shift Right Logical (0x80000000 >> 4 = 0x08000000)
    await evaluate_alu(dut, 0x80000000, 4, SRL)
    assert dut.result.value == 0x08000000

    # Shift Right Arithmetic (conserva el signo: 0x80000000 >> 4 = 0xF8000000)
    await evaluate_alu(dut, 0x80000000, 4, SRA)
    assert dut.result.value == 0xF8000000

@cocotb.test()
async def test_comparisons(dut):
    """Prueba SLT (con signo) y SLTU (sin signo)."""
    # SLT: -5 < 5 (Verdadero -> 1)
    await evaluate_alu(dut, 0xFFFFFFFB, 5, SLT)
    assert dut.result.value == 1

    # SLT: 5 < -5 (Falso -> 0)
    await evaluate_alu(dut, 5, 0xFFFFFFFB, SLT)
    assert dut.result.value == 0

    # SLTU: 0xFFFFFFFF < 1 (Falso -> 0)
    await evaluate_alu(dut, 0xFFFFFFFF, 1, SLTU)
    assert dut.result.value == 0

    # SLTU: 1 < 0xFFFFFFFF (Verdadero -> 1)
    await evaluate_alu(dut, 1, 0xFFFFFFFF, SLTU)
    assert dut.result.value == 1

@cocotb.test()
async def test_flags_zero(dut):
    """Prueba la bandera Zero."""
    await evaluate_alu(dut, 0, 0, SUB)
    assert dut.result.value == 0
    assert (get_flags(dut) & FLAG_ZERO) != 0