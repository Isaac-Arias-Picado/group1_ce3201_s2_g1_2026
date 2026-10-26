import cocotb
from cocotb.clock import Clock
from cocotb.triggers import RisingEdge, ReadOnly, Timer

CLK_PERIOD_NS = 20


async def start_clock(dut):
    cocotb.start_soon(Clock(dut.clk, CLK_PERIOD_NS, unit="ns").start())


@cocotb.test()
async def test_reset(dut):
    await start_clock(dut)
    dut.rst_n.value = 0
    dut.we.value    = 0
    dut.d.value     = 0x1234
    for _ in range(3):
        await RisingEdge(dut.clk)
    await Timer(1, unit="ns")
    assert dut.q.value == 0


@cocotb.test()
async def test_write(dut):
    await start_clock(dut)
    dut.rst_n.value = 0
    dut.we.value    = 0
    dut.d.value     = 0
    for _ in range(2):
        await RisingEdge(dut.clk)
    dut.rst_n.value = 1

    dut.we.value = 1
    dut.d.value  = 0xCAFE
    await RisingEdge(dut.clk)
    await Timer(1, unit="ns")
    assert dut.q.value == 0xCAFE

    # Escribir otro valor
    dut.d.value = 0x1234
    await RisingEdge(dut.clk)
    await Timer(1, unit="ns")
    assert dut.q.value == 0x1234


@cocotb.test()
async def test_hold(dut):
    """we=0 mantiene el valor."""
    await start_clock(dut)
    dut.rst_n.value = 0
    dut.we.value    = 0
    dut.d.value     = 0
    for _ in range(2):
        await RisingEdge(dut.clk)
    dut.rst_n.value = 1

    dut.we.value = 1
    dut.d.value  = 0xAAAA
    await RisingEdge(dut.clk)
    await Timer(1, unit="ns")
    assert dut.q.value == 0xAAAA

    dut.we.value = 0
    dut.d.value  = 0xBBBB
    for _ in range(3):
        await RisingEdge(dut.clk)
    await Timer(1, unit="ns")
    assert dut.q.value == 0xAAAA, "el registro debe mantener el valor si we=0"