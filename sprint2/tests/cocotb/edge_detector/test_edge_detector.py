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
    dut.sync_in.value = 0
    await ClockCycles(dut.clk, 2)
    dut.rst_n.value = 1
    await tick(dut)


@cocotb.test()
async def test_reset_no_pulse(dut):
    await start_clock(dut)
    await reset_dut(dut)
    assert int(dut.pulse_out.value) == 0


@cocotb.test()
async def test_single_cycle_pulse_on_rising_edge(dut):
    """El pulso dura un ciclo y no se repite aunque la entrada siga en alto."""
    await start_clock(dut)
    await reset_dut(dut)

    dut.sync_in.value = 1
    await Timer(1, unit="ns")
    assert int(dut.pulse_out.value) == 1, "el pulso debe aparecer al subir la entrada"

    await tick(dut)
    assert int(dut.pulse_out.value) == 0, "el pulso debe durar un solo ciclo"

    for _ in range(5):
        await tick(dut)
        assert int(dut.pulse_out.value) == 0, "mantener el boton no genera mas pulsos"


@cocotb.test()
async def test_no_pulse_on_falling_edge(dut):
    await start_clock(dut)
    await reset_dut(dut)

    dut.sync_in.value = 1
    await ClockCycles(dut.clk, 3)
    await Timer(1, unit="ns")

    dut.sync_in.value = 0
    await Timer(1, unit="ns")
    assert int(dut.pulse_out.value) == 0
    await tick(dut)
    assert int(dut.pulse_out.value) == 0


@cocotb.test()
async def test_one_pulse_per_press(dut):
    """3 pulsaciones largas generan exactamente 3 pulsos."""
    await start_clock(dut)
    await reset_dut(dut)

    pulses = 0
    for _ in range(3):
        dut.sync_in.value = 1
        for _ in range(4):
            await Timer(1, unit="ns")
            pulses += int(dut.pulse_out.value)
            await tick(dut)
        dut.sync_in.value = 0
        for _ in range(4):
            await Timer(1, unit="ns")
            pulses += int(dut.pulse_out.value)
            await tick(dut)

    assert pulses == 3, f"se esperaban 3 pulsos, se contaron {pulses}"