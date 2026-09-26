import cocotb
from cocotb.clock import Clock
from cocotb.triggers import RisingEdge, Timer, ClockCycles

CLK_PERIOD_NS = 10


async def start_clock(dut):
    cocotb.start_soon(Clock(dut.clk, CLK_PERIOD_NS, unit="ns").start())


async def tick(dut):
    await RisingEdge(dut.clk)
    await Timer(1, unit="ns")


async def run_released(dut):
    """Deja el sistema fuera de reset y estable."""
    dut.async_rst.value = 1
    await ClockCycles(dut.clk, 2)
    await Timer(1, unit="ns")
    dut.async_rst.value = 0
    await ClockCycles(dut.clk, 3)
    await Timer(1, unit="ns")
    assert int(dut.rst_n.value) == 1


@cocotb.test()
async def test_assert_is_asynchronous(dut):
    """Activar async_rst a mitad de ciclo baja rst_n sin esperar un flanco."""
    await start_clock(dut)
    await run_released(dut)

    await Timer(2, unit="ns")
    dut.async_rst.value = 1
    await Timer(1, unit="ns")
    assert int(dut.rst_n.value) == 0


@cocotb.test()
async def test_release_is_synchronous(dut):
    """Al soltar async_rst, rst_n sube recien tras 2 flancos de reloj."""
    await start_clock(dut)
    dut.async_rst.value = 1
    await ClockCycles(dut.clk, 3)
    await Timer(1, unit="ns")

    dut.async_rst.value = 0
    await Timer(1, unit="ns")
    assert int(dut.rst_n.value) == 0

    await tick(dut)
    assert int(dut.rst_n.value) == 0, "tras 1 flanco el reset sigue activo"
    await tick(dut)
    assert int(dut.rst_n.value) == 1, "tras 2 flancos el reset se libera"


@cocotb.test()
async def test_short_pulse_still_resets(dut):
    """Un pulso corto de async_rst entre flancos igual provoca un reset completo."""
    await start_clock(dut)
    await run_released(dut)

    await Timer(2, unit="ns")
    dut.async_rst.value = 1
    await Timer(2, unit="ns")
    dut.async_rst.value = 0
    await Timer(1, unit="ns")
    assert int(dut.rst_n.value) == 0, "el pulso corto debe haber reseteado"

    await tick(dut)
    await tick(dut)
    assert int(dut.rst_n.value) == 1, "se recupera tras 2 flancos"