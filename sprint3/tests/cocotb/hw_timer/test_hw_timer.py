import cocotb
from cocotb.clock import Clock
from cocotb.triggers import RisingEdge, ReadOnly, Timer

CLK_PERIOD_NS = 20


async def start_clock(dut):
    cocotb.start_soon(Clock(dut.clk, CLK_PERIOD_NS, unit="ns").start())


async def reset_dut(dut):
    dut.rst_n.value        = 0
    dut.start.value        = 0
    dut.soft_reset.value   = 0
    dut.busy.value         = 0
    dut.timer_limit.value  = 10
    for _ in range(3):
        await RisingEdge(dut.clk)
    dut.rst_n.value = 1
    await RisingEdge(dut.clk)


@cocotb.test()
async def test_reset(dut):
    await start_clock(dut)
    await reset_dut(dut)
    assert dut.count.value   == 0
    assert dut.timeout.value == 0


@cocotb.test()
async def test_count(dut):
    """Cuenta cuando busy=1."""
    await start_clock(dut)
    await reset_dut(dut)

    dut.timer_limit.value = 100
    dut.busy.value        = 1
    for _ in range(5):
        await RisingEdge(dut.clk)
    await Timer(1, unit="ns")
    assert dut.count.value == 5, f"esperaba 5, obtuve {int(dut.count.value)}"
    assert dut.timeout.value == 0


@cocotb.test()
async def test_timeout(dut):
    """Al llegar a timer_limit, timeout se activa."""
    await start_clock(dut)
    await reset_dut(dut)

    dut.timer_limit.value = 5
    dut.busy.value        = 1
    for _ in range(6):
        await RisingEdge(dut.clk)
    await Timer(1, unit="ns")
    assert dut.timeout.value == 1, "timeout debe activarse al llegar al límite"


@cocotb.test()
async def test_sticky(dut):
    """timeout se mantiene aunque busy caiga."""
    await start_clock(dut)
    await reset_dut(dut)

    dut.timer_limit.value = 3
    dut.busy.value        = 1
    for _ in range(5):
        await RisingEdge(dut.clk)
    await Timer(1, unit="ns")
    assert dut.timeout.value == 1

    dut.busy.value = 0
    for _ in range(3):
        await RisingEdge(dut.clk)
    await Timer(1, unit="ns")
    assert dut.timeout.value == 1, "timeout debe ser sticky"


@cocotb.test()
async def test_clear_start(dut):
    """start limpia count y timeout."""
    await start_clock(dut)
    await reset_dut(dut)

    dut.timer_limit.value = 3
    dut.busy.value        = 1
    for _ in range(5):
        await RisingEdge(dut.clk)
    await Timer(1, unit="ns")
    assert dut.timeout.value == 1

    dut.busy.value = 0
    dut.start.value = 1
    await RisingEdge(dut.clk)
    dut.start.value = 0
    await Timer(1, unit="ns")
    assert dut.timeout.value == 0, "start debe limpiar timeout"
    assert dut.count.value   == 0, "start debe limpiar count"


@cocotb.test()
async def test_clear_soft_reset(dut):
    """soft_reset limpia count y timeout."""
    await start_clock(dut)
    await reset_dut(dut)

    dut.timer_limit.value = 3
    dut.busy.value        = 1
    for _ in range(5):
        await RisingEdge(dut.clk)
    await Timer(1, unit="ns")
    assert dut.timeout.value == 1

    dut.busy.value = 0
    dut.soft_reset.value = 1
    await RisingEdge(dut.clk)
    dut.soft_reset.value = 0
    await Timer(1, unit="ns")
    assert dut.timeout.value == 0, "soft_reset debe limpiar timeout"