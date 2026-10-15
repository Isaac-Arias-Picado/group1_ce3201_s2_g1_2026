import cocotb
from cocotb.clock import Clock
from cocotb.triggers import RisingEdge, ReadOnly, Timer

CLK_PERIOD_NS = 20


async def start_clock(dut):
    cocotb.start_soon(Clock(dut.clk, CLK_PERIOD_NS, unit="ns").start())


async def reset_dut(dut):
    dut.rst_n.value        = 0
    dut.addr_offset.value  = 0
    dut.wdata.value        = 0
    dut.we.value           = 0
    dut.valid.value        = 0
    dut.busy.value         = 0
    dut.done_pulse.value   = 0
    dut.timeout_raw.value  = 0
    for _ in range(3):
        await RisingEdge(dut.clk)
    dut.rst_n.value = 1
    await RisingEdge(dut.clk)


async def mmio_write(dut, offset, value):
    dut.valid.value       = 1
    dut.we.value          = 1
    dut.addr_offset.value = offset
    dut.wdata.value       = value
    await RisingEdge(dut.clk)
    dut.valid.value = 0
    dut.we.value    = 0


async def mmio_read(dut, offset):
    dut.valid.value       = 1
    dut.we.value          = 0
    dut.addr_offset.value = offset
    await Timer(1, unit="ns")
    return int(dut.rdata.value)


@cocotb.test()
async def test_timer_limit_rw(dut):
    await start_clock(dut)
    await reset_dut(dut)

    await mmio_write(dut, 0x8, 0x00010000)
    await Timer(1, unit="ns")
    assert dut.timer_limit.value == 0x00010000
    assert await mmio_read(dut, 0x8) == 0x00010000


@cocotb.test()
async def test_threshold_rw(dut):
    await start_clock(dut)
    await reset_dut(dut)

    await mmio_write(dut, 0xC, 0x00000080)
    await Timer(1, unit="ns")
    assert dut.threshold.value == 0x00000080
    assert await mmio_read(dut, 0xC) == 0x00000080


@cocotb.test()
async def test_start_pulse(dut):
    """CTRL[0]=1 genera start."""
    await start_clock(dut)
    await reset_dut(dut)

    dut.valid.value       = 1
    dut.we.value          = 1
    dut.addr_offset.value = 0x0
    dut.wdata.value       = 0x1
    await Timer(1, unit="ns")
    assert dut.start.value == 1
    await RisingEdge(dut.clk)
    dut.valid.value = 0
    dut.we.value    = 0
    await Timer(1, unit="ns")
    assert dut.start.value == 0


@cocotb.test()
async def test_soft_reset_pulse(dut):
    await start_clock(dut)
    await reset_dut(dut)

    dut.valid.value       = 1
    dut.we.value          = 1
    dut.addr_offset.value = 0x0
    dut.wdata.value       = 0x2
    await Timer(1, unit="ns")
    assert dut.soft_reset.value == 1


@cocotb.test()
async def test_status_busy(dut):
    await start_clock(dut)
    await reset_dut(dut)

    dut.busy.value = 1
    await Timer(1, unit="ns")
    rdata = await mmio_read(dut, 0x4)
    assert (rdata & 0x1) == 1


@cocotb.test()
async def test_done_sticky(dut):
    """done_sticky se activa con pulso y se mantiene."""
    await start_clock(dut)
    await reset_dut(dut)

    dut.done_pulse.value = 1
    await RisingEdge(dut.clk)
    dut.done_pulse.value = 0
    await Timer(1, unit="ns")
    assert dut.done_sticky.value == 1

    rdata = await mmio_read(dut, 0x4)
    assert (rdata & 0x2) == 2


@cocotb.test()
async def test_timeout_sticky(dut):
    await start_clock(dut)
    await reset_dut(dut)

    dut.timeout_raw.value = 1
    await RisingEdge(dut.clk)
    dut.timeout_raw.value = 0
    await Timer(1, unit="ns")
    assert dut.timeout_sticky.value == 1

    rdata = await mmio_read(dut, 0x4)
    assert (rdata & 0x4) == 4


@cocotb.test()
async def test_start_clears_sticky(dut):
    """start limpia done y timeout sticky."""
    await start_clock(dut)
    await reset_dut(dut)

    dut.done_pulse.value  = 1
    dut.timeout_raw.value = 1
    await RisingEdge(dut.clk)
    dut.done_pulse.value  = 0
    dut.timeout_raw.value = 0
    await Timer(1, unit="ns")
    assert dut.done_sticky.value    == 1
    assert dut.timeout_sticky.value == 1

    await mmio_write(dut, 0x0, 0x1)
    await RisingEdge(dut.clk)
    await Timer(1, unit="ns")
    assert dut.done_sticky.value    == 0
    assert dut.timeout_sticky.value == 0