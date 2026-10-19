import cocotb
from cocotb.clock import Clock
from cocotb.triggers import RisingEdge, ReadOnly, Timer

CLK_PERIOD_NS = 20


async def start_clock(dut):
    cocotb.start_soon(Clock(dut.clk, CLK_PERIOD_NS, unit="ns").start())


async def reset_dut(dut):
    dut.rst_n.value      = 0
    dut.ledr_valid.value = 0
    dut.ledr_we.value    = 0
    dut.ledr_wdata.value = 0
    dut.hex_valid.value  = 0
    dut.hex_we.value     = 0
    dut.hex_wdata.value  = 0
    for _ in range(3):
        await RisingEdge(dut.clk)
    dut.rst_n.value = 1
    await RisingEdge(dut.clk)


@cocotb.test()
async def test_reset(dut):
    await start_clock(dut)
    await reset_dut(dut)
    assert dut.ledr_out.value == 0
    assert dut.hex_out.value  == 0


@cocotb.test()
async def test_ledr_write(dut):
    await start_clock(dut)
    await reset_dut(dut)

    dut.ledr_valid.value = 1
    dut.ledr_we.value    = 1
    dut.ledr_wdata.value = 0x3FF
    await RisingEdge(dut.clk)
    dut.ledr_valid.value = 0
    dut.ledr_we.value    = 0
    await Timer(1, unit="ns")
    assert dut.ledr_out.value == 0x3FF


@cocotb.test()
async def test_hex_write(dut):
    await start_clock(dut)
    await reset_dut(dut)

    dut.hex_valid.value = 1
    dut.hex_we.value    = 1
    dut.hex_wdata.value = 0xABCDEF
    await RisingEdge(dut.clk)
    dut.hex_valid.value = 0
    dut.hex_we.value    = 0
    await Timer(1, unit="ns")
    assert dut.hex_out.value == 0xABCDEF


@cocotb.test()
async def test_no_write_without_valid(dut):
    """Sin valid no hay escritura."""
    await start_clock(dut)
    await reset_dut(dut)

    dut.ledr_valid.value = 0
    dut.ledr_we.value    = 1
    dut.ledr_wdata.value = 0x3FF
    await RisingEdge(dut.clk)
    await Timer(1, unit="ns")
    assert dut.ledr_out.value == 0