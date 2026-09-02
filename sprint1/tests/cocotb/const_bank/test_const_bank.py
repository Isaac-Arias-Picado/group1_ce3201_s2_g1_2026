import cocotb
from cocotb.triggers import Timer

EXPECTED = {
    0: 0xFF,
    1: 0x01,
    2: 0xAA,
    3: 0x55,
    4: 0x0F,
    5: 0x04,
    6: 0x02,
    7: 0x03,
}


@cocotb.test()
async def test_const_bank_all_ops(dut):
    for op_value, expected_const in EXPECTED.items():
        dut.op.value = op_value
        await Timer(1, units="ns")
        assert dut.const_out.value == expected_const, (
            f"op={op_value}: esperaba {hex(expected_const)}, "
            f"obtuve {hex(dut.const_out.value)}"
        )
