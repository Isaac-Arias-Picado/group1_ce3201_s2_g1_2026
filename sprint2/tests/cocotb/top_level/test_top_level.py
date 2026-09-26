import cocotb
from cocotb.clock import Clock
from cocotb.triggers import ClockCycles

MENU_LOAD   = 0b00
MENU_REGS   = 0b01
MENU_OPCODE = 0b10
MENU_EXEC   = 0b11

OP_ADD = 0
OP_SUB = 1
OP_AND = 2
OP_OR  = 3
OP_XOR = 4
OP_SLL = 5
OP_SRL = 6
OP_SRA = 7

KEY_RESET = 0
KEY_STEP  = 1
KEY_LOAD  = 2
KEY_MODE  = 3

IDLE_KEYS = 0b1111  # los 4 botones en reposo

def bcd_digit(dut, idx):
    """Devuelve el dígito BCD `idx` (0 = unidades) del vector empaquetado bcd_digits[4:0][3:0]."""
    return (int(dut.bcd_digits.value) >> (4 * idx)) & 0xF
    
async def start_clock(dut):
    clock = Clock(dut.CLOCK_50, 20, units="ns")
    cocotb.start_soon(clock.start())


async def reset_dut(dut):
    dut.SW.value = 0
    dut.KEY.value = IDLE_KEYS
    await ClockCycles(dut.CLOCK_50, 2)
    dut.KEY.value = IDLE_KEYS & ~(1 << KEY_RESET) & 0xF
    await ClockCycles(dut.CLOCK_50, 5)
    dut.KEY.value = IDLE_KEYS
    await ClockCycles(dut.CLOCK_50, 6)


async def pulse_key(dut, bit_index, base_keys=IDLE_KEYS):
    dut.KEY.value = base_keys
    await ClockCycles(dut.CLOCK_50, 3)
    dut.KEY.value = base_keys & ~(1 << bit_index) & 0xF
    await ClockCycles(dut.CLOCK_50, 4)
    dut.KEY.value = base_keys
    await ClockCycles(dut.CLOCK_50, 4)


async def select_regs(dut, rd, rs1, rs2):
    dut.SW.value = (MENU_REGS << 6) | (rd << 4) | (rs1 << 2) | rs2
    await pulse_key(dut, KEY_LOAD)


async def select_opcode(dut, opcode):
    dut.SW.value = (MENU_OPCODE << 6) | opcode
    await pulse_key(dut, KEY_LOAD)


async def load_word(dut, value_16bit):
    dut.SW.value = (MENU_LOAD << 6)
    nibbles = [
        (value_16bit >> 12) & 0xF,
        (value_16bit >> 8) & 0xF,
        (value_16bit >> 4) & 0xF,
        value_16bit & 0xF,
    ]
    for nib in nibbles:
        dut.SW.value = (MENU_LOAD << 6) | nib
        await pulse_key(dut, KEY_LOAD)


async def run_exec_continuous(dut, wait_cycles=10):
    dut.SW.value = (MENU_EXEC << 6)
    dut.KEY.value = IDLE_KEYS  # KEY[3]=1 -> step_mode=0 (automatico)
    await ClockCycles(dut.CLOCK_50, wait_cycles)


@cocotb.test()
async def test_reset(dut):
    await start_clock(dut)
    await reset_dut(dut)

    assert dut.u_register_bank.reg_x1.reg_value.value == 0
    assert dut.u_register_bank.reg_x2.reg_value.value == 0
    assert dut.u_register_bank.reg_x3.reg_value.value == 0
    assert dut.exec_state_code.value == 0, "exec_fsm deberia arrancar en IDLE (00)"


@cocotb.test()
async def test_immediate_load(dut):
    await start_clock(dut)
    await reset_dut(dut)

    await select_regs(dut, rd=0b01, rs1=0b00, rs2=0b00)
    await load_word(dut, 0x0005)

    assert dut.u_register_bank.reg_x1.reg_value.value == 5, (
        f"x1 deberia ser 5, fue {int(dut.u_register_bank.reg_x1.reg_value.value)}"
    )


@cocotb.test()
async def test_x0_protection(dut):
    await start_clock(dut)
    await reset_dut(dut)

    await select_regs(dut, rd=0b00, rs1=0b00, rs2=0b00)
    await load_word(dut, 0x1234)

    await select_regs(dut, rd=0b01, rs1=0b00, rs2=0b01)
    await ClockCycles(dut.CLOCK_50, 2)

    assert dut.read_data1.value == 0, (
        f"x0 deberia leerse siempre como 0, se leyo {int(dut.read_data1.value)}"
    )


@cocotb.test()
async def test_menu_persistence(dut):
    await start_clock(dut)
    await reset_dut(dut)

    await select_regs(dut, rd=0b10, rs1=0b01, rs2=0b11)
    rd_after_capture  = int(dut.rd.value)
    rs1_after_capture = int(dut.rs1.value)
    rs2_after_capture = int(dut.rs2.value)

    dut.SW.value = (MENU_LOAD << 6)
    await ClockCycles(dut.CLOCK_50, 3)
    dut.SW.value = (MENU_OPCODE << 6)
    await ClockCycles(dut.CLOCK_50, 3)
    dut.SW.value = (MENU_EXEC << 6)
    await ClockCycles(dut.CLOCK_50, 3)

    assert int(dut.rd.value) == rd_after_capture, "rd no deberia cambiar solo por cambiar de menu"
    assert int(dut.rs1.value) == rs1_after_capture, "rs1 no deberia cambiar solo por cambiar de menu"
    assert int(dut.rs2.value) == rs2_after_capture, "rs2 no deberia cambiar solo por cambiar de menu"


@cocotb.test()
async def test_full_execution_positive(dut):
    await start_clock(dut)
    await reset_dut(dut)

    await select_regs(dut, rd=0b01, rs1=0b00, rs2=0b00)
    await load_word(dut, 5)

    await select_regs(dut, rd=0b10, rs1=0b00, rs2=0b00)
    await load_word(dut, 3)

    await select_regs(dut, rd=0b11, rs1=0b01, rs2=0b10)
    await select_opcode(dut, OP_ADD)

    await run_exec_continuous(dut)

    assert dut.u_register_bank.reg_x3.reg_value.value == 8, (
        f"x3 deberia ser 5+3=8, fue {int(dut.u_register_bank.reg_x3.reg_value.value)}"
    )
    assert dut.sign_bit.value == 0, "8 es positivo, sign_bit deberia ser 0"
    assert dut.HEX5.value == 0b1111111, "sin signo negativo, HEX5 deberia estar apagado"


@cocotb.test()
async def test_full_execution_negative_sign(dut):
    await start_clock(dut)
    await reset_dut(dut)

    await select_regs(dut, rd=0b01, rs1=0b00, rs2=0b00)
    await load_word(dut, 3)

    await select_regs(dut, rd=0b10, rs1=0b00, rs2=0b00)
    await load_word(dut, 5)

    await select_regs(dut, rd=0b11, rs1=0b01, rs2=0b10)
    await select_opcode(dut, OP_SUB)

    await run_exec_continuous(dut)

    result = dut.u_register_bank.reg_x3.reg_value.value.to_signed()
    assert result == -2, f"x3 deberia ser 3-5=-2, fue {result}"

    assert dut.sign_bit.value == 1, "resultado negativo, sign_bit deberia ser 1"
    assert int(dut.magnitude.value) == 2, (
        f"magnitude deberia ser 2, fue {int(dut.magnitude.value)}"
    )
    assert dut.HEX5.value == 0b0111111, "resultado negativo, HEX5 deberia mostrar el guion"
    assert bcd_digit(dut, 0) == 2, f"unidades del BCD deberian ser 2, fueron {bcd_digit(dut, 0)}"
    assert bcd_digit(dut, 1) == 0
    assert bcd_digit(dut, 2) == 0
    assert bcd_digit(dut, 3) == 0
    assert bcd_digit(dut, 4) == 0

@cocotb.test()
async def test_display_freezes_until_write_in_step_mode(dut):
    await start_clock(dut)
    await reset_dut(dut)

    await select_regs(dut, rd=0b01, rs1=0b00, rs2=0b00)
    await load_word(dut, 5)

    await select_regs(dut, rd=0b11, rs1=0b01, rs2=0b00)
    await select_opcode(dut, OP_ADD)

    value_before_exec = int(dut.display_value.value)

    dut.KEY.value = IDLE_KEYS & ~(1 << KEY_MODE) & 0xF  # KEY[3] mantenido primero
    await ClockCycles(dut.CLOCK_50, 4)  # esperar a que step_mode se asiente en 1
    dut.SW.value = (MENU_EXEC << 6)
    await ClockCycles(dut.CLOCK_50, 3)

    assert int(dut.display_value.value) == value_before_exec, (
        "display_value no deberia cambiar solo por entrar al menu de ejecucion"
    )

    await pulse_key(dut, KEY_STEP, base_keys=dut.KEY.value.integer)  # avanza a COMPUTE
    assert int(dut.display_value.value) == value_before_exec, (
        "display_value no deberia cambiar en el estado COMPUTE"
    )

    await pulse_key(dut, KEY_STEP, base_keys=dut.KEY.value.integer)  # avanza a WRITE
    await ClockCycles(dut.CLOCK_50, 2)

    assert int(dut.display_value.value) == 5, (
        f"display_value deberia actualizarse a 5 tras el estado WRITE, fue {int(dut.display_value.value)}"
    )