"""
Testbench cocotb para exec_fsm.sv (FSM de Ejecucion, Sprint 2).
"""

import cocotb
from cocotb.clock import Clock
from cocotb.triggers import RisingEdge, Timer, ClockCycles

MENU_EXEC = 0b11
MENU_OTHER = 0b01

IDLE, COMPUTE, WRITE, DONE = 0, 1, 2, 3

CLK_PERIOD_NS = 10


async def start_clock(dut):
    cocotb.start_soon(Clock(dut.clk, CLK_PERIOD_NS, units="ns").start())


async def reset_dut(dut):
    dut.rst_n.value = 0
    dut.menu.value = MENU_OTHER
    dut.step_mode.value = 0
    dut.step_pulse.value = 0
    await ClockCycles(dut.clk, 2)
    dut.rst_n.value = 1
    await RisingEdge(dut.clk)
    await Timer(1, units="ns")


async def tick(dut):
    """Un ciclo de reloj + settle, para leer las salidas combinacionales
    ya estables tras la actualizacion del registro de estado."""
    await RisingEdge(dut.clk)
    await Timer(1, units="ns")


async def pulse_step(dut):
    dut.step_pulse.value = 1
    await tick(dut)
    dut.step_pulse.value = 0


@cocotb.test()
async def test_reset_state(dut):
    await start_clock(dut)
    await reset_dut(dut)

    assert int(dut.state_code.value) == IDLE, "tras reset deberia estar en IDLE"
    assert dut.write_enable.value == 0, "write_enable no debe estar activo tras reset"


@cocotb.test()
async def test_idle_outside_exec_menu(dut):
    """Con menu != 2'b11 la FSM no debe moverse de IDLE ni escribir,
    aunque haya step_pulse o step_mode=0 (continuo)."""
    await start_clock(dut)
    await reset_dut(dut)

    dut.menu.value = MENU_OTHER
    dut.step_mode.value = 0  # continuo: si hubiera bug, avanzaria solo

    for _ in range(5):
        await tick(dut)
        assert int(dut.state_code.value) == IDLE
        assert dut.write_enable.value == 0

    # ni siquiera con pulsos de KEY[1] deberia moverse
    for _ in range(3):
        dut.step_mode.value = 1
        await pulse_step(dut)
        assert int(dut.state_code.value) == IDLE
        assert dut.write_enable.value == 0


@cocotb.test()
async def test_continuous_mode_free_running(dut):
    """En modo continuo (step_mode=0), la FSM recorre el ciclo completo
    sola, un estado por flanco de clk, y write_enable pulsa 1 ciclo
    exacto por vuelta, durante el estado WRITE."""
    await start_clock(dut)
    await reset_dut(dut)

    dut.menu.value = MENU_EXEC
    dut.step_mode.value = 0

    expected_sequence = [COMPUTE, WRITE, DONE, COMPUTE, WRITE, DONE, COMPUTE]
    expected_write_enable = [0, 1, 0, 0, 1, 0, 0]

    for exp_state, exp_we in zip(expected_sequence, expected_write_enable):
        await tick(dut)
        got_state = int(dut.state_code.value)
        assert got_state == exp_state, (
            f"secuencia continua: esperado estado {exp_state}, obtenido {got_state}"
        )
        assert int(dut.write_enable.value) == exp_we, (
            f"write_enable incorrecto en estado {got_state} (modo continuo)"
        )


@cocotb.test()
async def test_step_mode_holds_without_pulse(dut):
    """En modo paso a paso, sin step_pulse la FSM debe quedarse quieta
    indefinidamente."""
    await start_clock(dut)
    await reset_dut(dut)

    dut.menu.value = MENU_EXEC
    dut.step_mode.value = 1

    for _ in range(6):
        await tick(dut)
        assert int(dut.state_code.value) == IDLE, (
            "sin step_pulse, la FSM en modo paso a paso no debe avanzar"
        )
        assert dut.write_enable.value == 0


@cocotb.test()
async def test_step_mode_advances_one_state_per_pulse(dut):
    """Cada pulso de KEY[1] (step_pulse) debe avanzar exactamente un
    estado, ni mas ni menos."""
    await start_clock(dut)
    await reset_dut(dut)

    dut.menu.value = MENU_EXEC
    dut.step_mode.value = 1

    expected_sequence = [COMPUTE, WRITE, DONE, COMPUTE, WRITE]
    expected_write_enable = [0, 1, 0, 0, 1]

    for exp_state, exp_we in zip(expected_sequence, expected_write_enable):
        await pulse_step(dut)
        got_state = int(dut.state_code.value)
        assert got_state == exp_state, (
            f"modo paso a paso: esperado estado {exp_state}, obtenido {got_state}"
        )
        assert int(dut.write_enable.value) == exp_we, (
            f"write_enable incorrecto en estado {got_state} (modo paso a paso)"
        )

    # sin un nuevo pulso, no debe seguir avanzando por si sola
    state_before = int(dut.state_code.value)
    for _ in range(3):
        await tick(dut)
        assert int(dut.state_code.value) == state_before, (
            "entre pulsos de KEY[1], el estado no debe cambiar solo"
        )


@cocotb.test()
async def test_leaving_exec_menu_mid_cycle_aborts_write(dut):
    """Si el usuario sale del menu de ejecucion justo antes/durante WRITE,
    la escritura se corta y la FSM vuelve a IDLE."""
    await start_clock(dut)
    await reset_dut(dut)

    dut.menu.value = MENU_EXEC
    dut.step_mode.value = 1

    await pulse_step(dut)  # -> COMPUTE
    assert int(dut.state_code.value) == COMPUTE

    # el usuario suelta el modo ejecucion justo antes de que se confirme
    # la escritura (deberia haber sido el siguiente paso)
    dut.menu.value = MENU_OTHER
    await tick(dut)

    assert int(dut.state_code.value) == IDLE, (
        "al salir del menu de ejecucion, la FSM debe volver a IDLE"
    )
    assert dut.write_enable.value == 0, (
        "no debe confirmarse ninguna escritura si se abandona el menu de ejecucion"
    )