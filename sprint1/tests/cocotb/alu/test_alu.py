"""
Testbench generico y autoverificable para el modulo alu (alu.sv).

Lee el parametro WIDTH directamente del DUT, asi que el mismo archivo
sirve tanto para la ALU de 8 bits (Sprint 1) como para la de 16 bits
(Sprint 2). El ancho se fija al compilar via el Makefile:

    make            # WIDTH=8  (default, compatibilidad con Sprint 1)
    make WIDTH=16   # WIDTH=16 (uso real en el datapath de Sprint 2)

Cada caso compara resultado + las 4 banderas (Zero, Negative, Carry,
Overflow) contra un modelo de referencia en Python, en vez de repetir
valores esperados a mano.
"""

import math
import random

import cocotb
from cocotb.triggers import Timer

OPS = {
    "ADD": 0b000,
    "SUB": 0b001,
    "AND": 0b010,
    "OR":  0b011,
    "XOR": 0b100,
    "SLL": 0b101,
    "SRL": 0b110,
    "SRA": 0b111,
}

# flags_t es un packed struct { Zero; Negative; Carry; Overflow }.
# En SystemVerilog el primer campo declarado cae en el bit MAS significativo.
FLAG_ZERO_BIT = 3
FLAG_NEGATIVE_BIT = 2
FLAG_CARRY_BIT = 1
FLAG_OVERFLOW_BIT = 0


def to_signed(val, width):
    val &= (1 << width) - 1
    if val & (1 << (width - 1)):
        return val - (1 << width)
    return val


def to_unsigned(val, width):
    return val & ((1 << width) - 1)


def shift_amount(val, width):
    # el hardware solo usa los bits bajos necesarios: src_b[$clog2(WIDTH)-1:0]
    bits = max(1, math.ceil(math.log2(width)))
    return val & ((1 << bits) - 1)


def alu_model(a_u, b_u, op_name, width):
    """Modelo de referencia. a_u y b_u ya son enteros sin signo de 'width' bits."""
    mask = (1 << width) - 1
    a_s = to_signed(a_u, width)

    if op_name == "SUB":
        operand_b_u = to_unsigned(~b_u + 1, width)
    else:
        operand_b_u = b_u

    sum_ext = a_u + operand_b_u
    sum_res = sum_ext & mask

    if op_name in ("ADD", "SUB"):
        result = sum_res
    elif op_name == "AND":
        result = a_u & b_u
    elif op_name == "OR":
        result = a_u | b_u
    elif op_name == "XOR":
        result = a_u ^ b_u
    elif op_name == "SLL":
        result = to_unsigned(a_u << shift_amount(b_u, width), width)
    elif op_name == "SRL":
        result = a_u >> shift_amount(b_u, width)
    elif op_name == "SRA":
        result = to_unsigned(a_s >> shift_amount(b_u, width), width)
    else:
        result = 0

    flags = {}
    flags["Zero"] = int(result == 0)
    flags["Negative"] = int((result >> (width - 1)) & 1)

    if op_name in ("ADD", "SUB"):
        flags["Carry"] = int((sum_ext >> width) & 1)
        msb_a = (a_u >> (width - 1)) & 1
        msb_b = (operand_b_u >> (width - 1)) & 1
        msb_r = (result >> (width - 1)) & 1
        flags["Overflow"] = int(
            (not msb_a and not msb_b and msb_r) or (msb_a and msb_b and not msb_r)
        )
    else:
        flags["Carry"] = 0
        flags["Overflow"] = 0

    return result, flags


def get_flag(dut, bit_index):
    return (int(dut.flags.value) >> bit_index) & 1


async def apply_and_check(dut, width, a_u, b_u, op_name, msg=""):
    dut.src_a.value = to_unsigned(a_u, width)
    dut.src_b.value = to_unsigned(b_u, width)
    dut.op.value = OPS[op_name]
    await Timer(1, units="ns")

    exp_result, exp_flags = alu_model(a_u, b_u, op_name, width)
    got_result = int(dut.result.value)

    assert got_result == exp_result, (
        f"{op_name}: a={a_u} b={b_u} width={width} -> "
        f"result esperado={exp_result}, obtenido={got_result} {msg}"
    )
    assert get_flag(dut, FLAG_ZERO_BIT) == exp_flags["Zero"], (
        f"{op_name}: bandera Zero incorrecta {msg}"
    )
    assert get_flag(dut, FLAG_NEGATIVE_BIT) == exp_flags["Negative"], (
        f"{op_name}: bandera Negative incorrecta {msg}"
    )
    assert get_flag(dut, FLAG_CARRY_BIT) == exp_flags["Carry"], (
        f"{op_name}: bandera Carry incorrecta {msg}"
    )
    assert get_flag(dut, FLAG_OVERFLOW_BIT) == exp_flags["Overflow"], (
        f"{op_name}: bandera Overflow incorrecta {msg}"
    )


@cocotb.test()
async def test_alu_directed_cases(dut):
    """Casos dirigidos: limites de rango, cero, overflow real y falso overflow."""
    width = int(dut.WIDTH.value)
    max_pos = (1 << (width - 1)) - 1
    min_neg = -(1 << (width - 1))

    cases = [
        (max_pos, max_pos, "ADD", "overflow real: pos_max + pos_max"),
        (min_neg, -1, "ADD", "neg + neg cerca del limite inferior"),
        (min_neg, 1, "SUB", "overflow real: min_neg - 1"),
        (5, -3, "ADD", "signos opuestos, no debe haber falso overflow"),
        (-5, -5, "SUB", "mismos signos en SUB, no debe haber falso overflow"),
        (0, 0, "ADD", "resultado cero -> flag Zero en 1"),
        (min_neg, 0, "ADD", "resultado negativo -> flag Negative en 1"),
        (-1, 1, "ADD", "genera acarreo con resultado cero"),
        (0b1010, 0b0110, "AND", "AND basico bit a bit"),
        (0b1010, 0b0110, "OR", "OR basico bit a bit"),
        (0b1010, 0b0110, "XOR", "XOR basico bit a bit"),
        (1, 1, "SLL", "shift logico a la izquierda basico"),
        (-8, 1, "SRA", "SRA debe retener el bit de signo (negativo)"),
        (40, 2, "SRA", "SRA sin extension de signo (positivo)"),
        (8, 1, "SRL", "shift logico a la derecha basico"),
        (1, width, "SLL", "el shift solo usa los log2(WIDTH) bits bajos de src_b"),
    ]

    for a, b, op_name, desc in cases:
        a_u = to_unsigned(a, width)
        b_u = to_unsigned(b, width)
        await apply_and_check(dut, width, a_u, b_u, op_name, desc)


@cocotb.test()
async def test_alu_random_all_ops(dut):
    """Barrido aleatorio para cada operacion, comparado contra el modelo de referencia."""
    width = int(dut.WIDTH.value)
    random.seed(1234)

    for op_name in OPS:
        for _ in range(100):
            a_u = random.randint(0, (1 << width) - 1)
            b_u = random.randint(0, (1 << width) - 1)
            await apply_and_check(dut, width, a_u, b_u, op_name)
