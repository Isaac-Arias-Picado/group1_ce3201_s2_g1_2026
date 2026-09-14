"""
Testbench cocotb para input_fsm.sv (FSM de Ensamblaje, Sprint 2).
"""
import cocotb
from cocotb.clock import Clock
from cocotb.triggers import RisingEdge, Timer, ClockCycles

MENU_LOAD = 0b00
MENU_OTHER = 0b01

CLK_PERIOD_NS = 10


async def start_clock(dut):
    cocotb.start_soon(Clock(dut.clk, CLK_PERIOD_NS, units="ns").start())


async def reset_dut(dut):
    dut.rst_n.value = 0
    dut.menu.value = MENU_LOAD
    dut.load_pulse.value = 0
    dut.nibble_in.value = 0
    await ClockCycles(dut.clk, 2)
    dut.rst_n.value = 1
    await RisingEdge(dut.clk)
    await Timer(1, units="ns")


async def pulse_load(dut, nibble_value):
    """Genera un pulso de load_pulse de exactamente UN ciclo de reloj,
    con nibble_in ya estable en el valor deseado antes del flanco."""
    dut.nibble_in.value = nibble_value
    dut.load_pulse.value = 1
    await RisingEdge(dut.clk)
    await Timer(1, units="ns")
    dut.load_pulse.value = 0


async def idle_cycle(dut):
    await RisingEdge(dut.clk)
    await Timer(1, units="ns")


@cocotb.test()
async def test_reset_state(dut):
    """Tras el reset, el modulo debe estar listo para el primer nibble."""
    await start_clock(dut)
    await reset_dut(dut)

    assert dut.assembled_word.value == 0, "assembled_word deberia ser 0 tras reset"
    assert dut.word_ready.value == 0, "word_ready deberia ser 0 tras reset"
    assert dut.nibble_count.value == 0, "nibble_count deberia ser 0 tras reset"


@cocotb.test()
async def test_full_assembly_sequence(dut):
    """Carga 4 nibbles (0xA, 0xB, 0xC, 0xD) y verifica la palabra final 0xABCD."""
    await start_clock(dut)
    await reset_dut(dut)
    dut.menu.value = MENU_LOAD

    nibbles = [0xA, 0xB, 0xC, 0xD]
    expected_counts_after_each = [1, 2, 3, 3]  # el 4to deja el contador saturado en 3

    for i, nib in enumerate(nibbles):
        await pulse_load(dut, nib)
        await Timer(1, units="ns")

        got_count = int(dut.nibble_count.value)
        assert got_count == expected_counts_after_each[i], (
            f"nibble_count tras cargar nibble #{i}: esperado "
            f"{expected_counts_after_each[i]}, obtenido {got_count}"
        )

        if i < len(nibbles) - 1:
            assert dut.word_ready.value == 0, (
                f"word_ready no deberia estar activo antes del ultimo nibble (i={i})"
            )
        else:
            assert dut.word_ready.value == 1, (
                "word_ready deberia activarse justo tras el 4to nibble"
            )

    expected_word = 0xABCD
    got_word = int(dut.assembled_word.value)
    assert got_word == expected_word, (
        f"assembled_word esperado=0x{expected_word:04X}, obtenido=0x{got_word:04X}"
    )


@cocotb.test()
async def test_ignores_pulses_outside_load_menu(dut):
    """Si menu != 2'b00, los pulsos de KEY[2] no deben tocar assembled_word."""
    await start_clock(dut)
    await reset_dut(dut)
    dut.menu.value = MENU_OTHER

    for _ in range(4):
        await pulse_load(dut, 0xF)
        await Timer(1, units="ns")
        assert dut.assembled_word.value == 0, (
            "assembled_word no deberia cambiar con menu distinto de carga (00)"
        )
        assert dut.nibble_count.value == 0, (
            "nibble_count debe leerse en 0 fuera del menu de carga"
        )
        assert dut.word_ready.value == 0


@cocotb.test()
async def test_menu_switch_restarts_assembly(dut):
    """Salir del menu de carga a la mitad de un ensamblaje reinicia el progreso."""
    await start_clock(dut)
    await reset_dut(dut)
    dut.menu.value = MENU_LOAD

    # Carga solo 2 de los 4 nibbles
    await pulse_load(dut, 0x1)
    await pulse_load(dut, 0x2)
    assert int(dut.nibble_count.value) == 2, "deberian llevarse 2 nibbles cargados"

    # El usuario cambia de menu (por ejemplo, a Sel. Regs) y luego vuelve
    dut.menu.value = MENU_OTHER
    await idle_cycle(dut)
    assert int(dut.nibble_count.value) == 0, (
        "nibble_count debe verse en 0 en cuanto se sale del menu de carga"
    )

    dut.menu.value = MENU_LOAD
    await idle_cycle(dut)
    assert int(dut.nibble_count.value) == 0, (
        "al volver al menu de carga, el ensamblaje debe reiniciar desde cero"
    )

    # Cargar los 4 nibbles de nuevo debe producir una palabra limpia,
    # sin restos de los nibbles cargados antes del cambio de menu
    nibbles = [0x1, 0x2, 0x3, 0x4]
    for nib in nibbles:
        await pulse_load(dut, nib)

    assert int(dut.assembled_word.value) == 0x1234, (
        "la palabra ensamblada no deberia arrastrar nibbles de un intento anterior"
    )


@cocotb.test()
async def test_done_state_is_stable(dut):
    """Una vez completa la palabra, debe mantenerse estable ante mas pulsos
    hasta que se abandona el menu de carga."""
    await start_clock(dut)
    await reset_dut(dut)
    dut.menu.value = MENU_LOAD

    for nib in [0x5, 0x6, 0x7, 0x8]:
        await pulse_load(dut, nib)

    assert int(dut.assembled_word.value) == 0x5678
    assert dut.word_ready.value == 1

    # Pulsos adicionales en DONE no deben alterar la palabra ya ensamblada
    for _ in range(3):
        await pulse_load(dut, 0xF)
        assert int(dut.assembled_word.value) == 0x5678, (
            "assembled_word no deberia cambiar mientras el modulo esta en DONE"
        )
        assert dut.word_ready.value == 1

    # Salir y volver al menu de carga si debe reiniciar el progreso
    dut.menu.value = MENU_OTHER
    await idle_cycle(dut)
    dut.menu.value = MENU_LOAD
    await idle_cycle(dut)
    assert dut.word_ready.value == 0, (
        "word_ready debe bajar al reiniciar el ensamblaje tras salir del menu"
    )
    assert int(dut.nibble_count.value) == 0


@cocotb.test()
async def test_load_pulse_contract_single_cycle(dut):
    """Documenta el contrato de load_pulse: si se mantiene en alto mas de un
    ciclo (mal uso, sin el edge_detector de por medio), el modulo avanza un
    nibble por cada ciclo de reloj, no solo uno."""
    await start_clock(dut)
    await reset_dut(dut)
    dut.menu.value = MENU_LOAD

    dut.nibble_in.value = 0x1
    dut.load_pulse.value = 1
    await RisingEdge(dut.clk)
    await Timer(1, units="ns")
    assert int(dut.nibble_count.value) == 1

    # load_pulse SIGUE en alto (mal uso): avanza otro nibble en el siguiente ciclo
    dut.nibble_in.value = 0x2
    await RisingEdge(dut.clk)
    await Timer(1, units="ns")
    assert int(dut.nibble_count.value) == 2, (
        "con load_pulse sostenido, el modulo consume un nibble por ciclo: "
        "el pulso DEBE generarse con un edge_detector aguas arriba (KEY[2])"
    )

    dut.load_pulse.value = 0