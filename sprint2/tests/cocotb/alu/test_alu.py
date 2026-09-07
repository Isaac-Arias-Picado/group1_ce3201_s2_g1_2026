import cocotb
from cocotb.triggers import Timer
import random

WIDTH = 8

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


def to_signed(val, width):
    if val & (1 << (width - 1)):
        return val - (1 << width)
    return val


def to_unsigned(val, width):
    return val & ((1 << width) - 1)

FLAG_OVERFLOW_BIT = 0
FLAG_CARRY_BIT = 1
FLAG_NEGATIVE_BIT = 2
FLAG_ZERO_BIT = 3

def get_flag(dut, bit_index):
    return (int(dut.flags.value) >> bit_index) & 1

@cocotb.test()
async def test_add_opposite_signs_no_false_overflow(dut):
    dut.op.value = OPS["ADD"]

    for _ in range(50):
        a = random.randint(0, (1 << (WIDTH - 1)) - 1)
        b = -random.randint(1, 1 << (WIDTH - 1))
        dut.src_a.value = to_unsigned(a, WIDTH)
        dut.src_b.value = to_unsigned(b, WIDTH)
        await Timer(1, units="ns")

        assert get_flag(dut, FLAG_OVERFLOW_BIT)== 0, (
            f"Falso overflow: a={a}, b={b} (signos opuestos, ADD)"
        )


@cocotb.test()
async def test_sub_equal_signs_no_false_overflow(dut):
    dut.op.value = OPS["SUB"]

    for _ in range(50):
        sign = random.choice([1, -1])
        a = sign * random.randint(0, (1 << (WIDTH - 1)) - 1)
        b = sign * random.randint(0, (1 << (WIDTH - 1)) - 1)
        dut.src_a.value = to_unsigned(a, WIDTH)
        dut.src_b.value = to_unsigned(b, WIDTH)
        await Timer(1, units="ns")

        assert get_flag(dut, FLAG_OVERFLOW_BIT) == 0, (
            f"Falso overflow: a={a}, b={b} (mismo signo, SUB)"
        )


@cocotb.test()
async def test_add_real_overflow_detected(dut):
    dut.op.value = OPS["ADD"]

    max_pos = (1 << (WIDTH - 1)) - 1
    dut.src_a.value = max_pos
    dut.src_b.value = max_pos
    await Timer(1, units="ns")

    assert get_flag(dut, FLAG_OVERFLOW_BIT)== 1, (
        "No se detecto overflow real al sumar dos positivos maximos"
    )


@cocotb.test()
async def test_sub_real_overflow_detected(dut):
    dut.op.value = OPS["SUB"]

    min_neg = -(1 << (WIDTH - 1))
    dut.src_a.value = to_unsigned(min_neg, WIDTH)
    dut.src_b.value = 1
    await Timer(1, units="ns")

    assert get_flag(dut, FLAG_OVERFLOW_BIT) == 1, (
        "No se detecto overflow real al restar 1 del minimo negativo"
    )


@cocotb.test()
async def test_sra_sign_retention_negative(dut):
    dut.op.value = OPS["SRA"]

    negative_value = to_unsigned(-8, WIDTH)
    dut.src_a.value = negative_value
    dut.src_b.value = 1
    await Timer(1, units="ns")

    result = to_signed(int(dut.result.value), WIDTH)
    expected = -8 >> 1

    assert result == expected, (
        f"SRA no preservo el signo: esperaba {expected}, obtuve {result}"
    )
    assert (int(dut.result.value) >> (WIDTH - 1)) & 1 == 1, (
        "El bit de signo (MSB) deberia seguir en 1 tras SRA de un negativo"
    )


@cocotb.test()
async def test_sra_positive_no_sign_extension(dut):
    dut.op.value = OPS["SRA"]

    positive_value = 40
    dut.src_a.value = positive_value
    dut.src_b.value = 2
    await Timer(1, units="ns")

    result = to_signed(int(dut.result.value), WIDTH)
    expected = 40 >> 2

    assert result == expected, (
        f"SRA de positivo incorrecto: esperaba {expected}, obtuve {result}"
    )
