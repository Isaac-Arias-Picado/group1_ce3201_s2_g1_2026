import cocotb
from cocotb.triggers import Timer

@cocotb.test()
async def test_valid_parity_sequence(dut):
    """Test the unit with a valid parity sequence."""
    dut._log.info("Driving valid parity inputs.")
    
    dut.data.value = 0b0000
    dut.p_even.value = 0
    dut.p_odd.value = 1
    await Timer(10, units='ns')
    assert dut.valid.value == 1, "valid deberia ser 1"
    assert dut.error_even.value == 0, "error_even deberia ser 0"
    assert dut.error_odd.value == 0, "error_odd deberia ser 0"
    
    dut.data.value = 0b1111
    dut.p_even.value = 0
    dut.p_odd.value = 1
    await Timer(10, units='ns')
    assert dut.valid.value == 1, "valid deberia ser 1"
    
    dut._log.info("Valid parity tests passed!")

@cocotb.test()
async def test_invalid_parity_sequence(dut):
    """Test the unit with an invalid parity sequence to ensure error flagging."""
    dut._log.info("Driving invalid parity inputs.")
    
    dut.data.value = 0b0001
    dut.p_even.value = 0
    dut.p_odd.value = 1
    await Timer(10, units='ns')
    assert dut.valid.value == 0, "valid deberia ser 0"
    assert dut.error_even.value == 1, "error_even deberia ser 1"
    
    dut.data.value = 0b0000
    dut.p_even.value = 0
    dut.p_odd.value = 0
    await Timer(10, units='ns')
    assert dut.valid.value == 0, "valid deberia ser 0"
    assert dut.error_odd.value == 1, "error_odd deberia ser 1"
    
    dut._log.info("Invalid parity tests passed!")