import cocotb
from cocotb.triggers import Timer
from itertools import product


def sign_extend_6_to_8(concat_6bit):
    if concat_6bit & 0b100000:
        return concat_6bit | 0b11000000
    return concat_6bit


@cocotb.test()
async def test_ctrl_decoder_passthrough(dut):
    dut.sw_ctrl.value = 0b0101
    dut.src0_raw.value = 3
    dut.src1_raw.value = 5
    await Timer(1, units="ns")

    assert dut.op.value == 0b101
    assert dut.modo.value == 0
    assert dut.src_a_modo_a.value == 3
    assert dut.src_b_modo_a.value == 5


@cocotb.test()
async def test_ctrl_decoder_modo_bit(dut):
    dut.src0_raw.value = 0
    dut.src1_raw.value = 0

    dut.sw_ctrl.value = 0b0000
    await Timer(1, units="ns")
    assert dut.modo.value == 0

    dut.sw_ctrl.value = 0b1000
    await Timer(1, units="ns")
    assert dut.modo.value == 1


@cocotb.test()
async def test_ctrl_decoder_sign_extension_exhaustive(dut):
    dut.sw_ctrl.value = 0

    for src1, src0 in product(range(8), range(8)):
        dut.src1_raw.value = src1
        dut.src0_raw.value = src0
        await Timer(1, units="ns")

        concat_6bit = (src1 << 3) | src0
        expected = sign_extend_6_to_8(concat_6bit)

        assert dut.operand_8bit.value == expected, (
            f"src1={src1}, src0={src0}: "
            f"esperaba {bin(expected)}, obtuve {bin(dut.operand_8bit.value)}"
        )
