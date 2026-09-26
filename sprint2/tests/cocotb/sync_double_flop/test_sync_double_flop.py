import cocotb
from cocotb.clock import Clock
from cocotb.triggers import RisingEdge, Timer, ClockCycles

CLK_PERIOD_NS = 10


async def start_clock(dut):
    cocotb.start_soon(Clock(dut.clk, CLK_PERIOD_NS, unit="ns").start())


async def tick(dut):
    await RisingEdge(dut.clk)
    await Timer(1, unit="ns")


async def reset_dut(dut):
    dut.rst_n.value = 0
    dut.async_in.value = 0
    await ClockCycles(dut.clk, 2)
    dut.rst_n.value = 1
    await tick(dut)


@cocotb.test()
async def test_reset_forces_zero(dut):
    """Con rst_n activo, la salida es 0 aunque la entrada este en 1."""
    await start_clock(dut)
    dut.async_in.value = 1
    dut.rst_n.value = 0
    await ClockCycles(dut.clk, 3)
    await Timer(1, unit="ns")
    assert int(dut.sync_out.value) == 0


@cocotb.test()
async def test_two_cycle_latency_rising(dut):
    """Un 0->1 en la entrada aparece en la salida tras exactamente 2 flancos."""
    await start_clock(dut)
    await reset_dut(dut)

    dut.async_in.value = 1
    await tick(dut)
    assert int(dut.sync_out.value) == 0, "tras 1 flanco solo cambio la etapa metaestable"
    await tick(dut)
    assert int(dut.sync_out.value) == 1, "tras 2 flancos debe llegar a la salida"


@cocotb.test()
async def test_two_cycle_latency_falling(dut):
    """Un 1->0 tambien tarda exactamente 2 flancos."""
    await start_clock(dut)
    await reset_dut(dut)

    dut.async_in.value = 1
    await ClockCycles(dut.clk, 3)
    await Timer(1, unit="ns")
    assert int(dut.sync_out.value) == 1

    dut.async_in.value = 0
    await tick(dut)
    assert int(dut.sync_out.value) == 1
    await tick(dut)
    assert int(dut.sync_out.value) == 0


@cocotb.test()
async def test_glitch_between_edges_not_sampled(dut):
    """Un pulso que sube y baja entre dos flancos nunca se muestrea."""
    await start_clock(dut)
    await reset_dut(dut)

    await Timer(2, unit="ns")
    dut.async_in.value = 1
    await Timer(3, unit="ns")
    dut.async_in.value = 0

    for _ in range(3):
        await tick(dut)
        assert int(dut.sync_out.value) == 0