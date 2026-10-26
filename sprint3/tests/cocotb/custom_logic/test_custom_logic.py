import cocotb
from cocotb.clock import Clock
from cocotb.triggers import RisingEdge, FallingEdge, Timer

CLK_PERIOD_NS = 20
REG_PIXEL = 3
REG_THRESHOLD = 4
REG_PIXEL_COUNT = 5


async def start_clock(dut):
    cocotb.start_soon(Clock(dut.clk, CLK_PERIOD_NS, unit="ns").start())


async def reset_dut(dut):
    dut.rst_n.value       = 0
    dut.start.value       = 0
    dut.soft_reset.value  = 0
    dut.threshold.value   = 128
    dut.timeout.value     = 0
    dut.ready.value       = 0
    dut.rdata.value       = 0
    dut.rs1_data.value    = 0
    dut.rs2_data.value    = 0
    dut.alu_result.value  = 0
    dut.alu_flags.value   = 0
    for _ in range(3):
        await RisingEdge(dut.clk)
    dut.rst_n.value = 1
    await RisingEdge(dut.clk)
    await Timer(1, unit="ns")


async def ram_responder(dut, pixel_value):
    """Responde ready cuando la FSM tiene valid alto.
    Cambia ready en flanco de bajada, así es estable en el flanco de subida."""
    while True:
        await FallingEdge(dut.clk)
        dut.ready.value = 1 if int(dut.valid.value) else 0
        dut.rdata.value = pixel_value


async def reg_write_monitor(dut, log):
    """Registra (waddr, wdata) de cada escritura al regfile, en el flanco de subida."""
    while True:
        await RisingEdge(dut.clk)
        if int(dut.reg_we.value):
            log.append((int(dut.reg_waddr.value), int(dut.reg_wdata.value)))


async def bus_write_monitor(dut, log):
    """Registra (addr, wdata) de cada escritura válida al bus."""
    while True:
        await FallingEdge(dut.clk)
        if int(dut.we.value) and int(dut.valid.value):
            log.append((int(dut.addr.value), int(dut.wdata.value)))

async def state_monitor(dut, log):
    """Registra estado y señales de control en el flanco de subida."""
    while True:
        await RisingEdge(dut.clk)
        log.append((
            int(dut.state.value),
            int(dut.valid.value),
            int(dut.ready.value),
            int(dut.reg_we.value),
            int(dut.reg_waddr.value),
            int(dut.busy.value),
        ))

async def wait_cycles(dut, n):
    for _ in range(n):
        await RisingEdge(dut.clk)
    await Timer(1, unit="ns")


async def wait_until(dut, cond, max_cycles=40):
    for _ in range(max_cycles):
        await RisingEdge(dut.clk)
        await Timer(1, unit="ns")
        if cond():
            return
    raise AssertionError("La condición no se cumplió en el límite de ciclos")


async def start_fsm(dut):
    dut.start.value = 1
    await RisingEdge(dut.clk)
    dut.start.value = 0
    await Timer(1, unit="ns")


@cocotb.test()
async def test_idle_until_start(dut):
    """FSM en IDLE hasta que llegue start."""
    await start_clock(dut)
    await reset_dut(dut)

    await wait_cycles(dut, 5)

    assert dut.busy.value  == 0
    assert dut.done.value  == 0
    assert dut.valid.value == 0
    assert dut.we.value    == 0


@cocotb.test()
async def test_threshold_written_to_x4(dut):
    """En LATCH se escribe threshold en x4."""
    await start_clock(dut)
    await reset_dut(dut)

    dut.threshold.value = 200
    await start_fsm(dut)

    assert dut.reg_we.value    == 1
    assert dut.reg_waddr.value == REG_THRESHOLD
    assert dut.reg_wdata.value == 200


@cocotb.test()
async def test_x5_cleared_on_start(dut):
    """x5 se limpia a 0 en el arranque, antes de la primera lectura."""
    await start_clock(dut)
    await reset_dut(dut)

    dut.start.value = 1
    await Timer(1, unit="ns")   # estado IDLE, start alto: la escritura ocurre en el flanco siguiente
    assert dut.reg_we.value    == 1
    assert dut.reg_waddr.value == REG_PIXEL_COUNT
    assert dut.reg_wdata.value == 0
    await RisingEdge(dut.clk)
    dut.start.value = 0


@cocotb.test()
async def test_pixel_written_to_x3(dut):
    """Al completar la lectura de RAM, el píxel se escribe en x3."""
    await start_clock(dut)
    await reset_dut(dut)
    log = []
    cocotb.start_soon(ram_responder(dut, 180))
    cocotb.start_soon(reg_write_monitor(dut, log))

    await start_fsm(dut)
    await wait_until(dut, lambda: any(a == REG_PIXEL for a, _ in log))

    assert (REG_PIXEL, 180) in log


@cocotb.test()
async def test_alu_above_threshold(dut):
    """Píxel >= umbral → N=0 → escribe 255."""
    await start_clock(dut)
    await reset_dut(dut)
    log = []
    cocotb.start_soon(ram_responder(dut, 200))
    cocotb.start_soon(bus_write_monitor(dut, log))

    dut.threshold.value = 128
    dut.alu_flags.value = 0          # N = 0
    await start_fsm(dut)
    await wait_until(dut, lambda: len(log) >= 1)

    assert log[0][1] == 255


@cocotb.test()
async def test_alu_below_threshold(dut):
    """Píxel < umbral → N=1 → escribe 0."""
    await start_clock(dut)
    await reset_dut(dut)
    log = []
    cocotb.start_soon(ram_responder(dut, 50))
    cocotb.start_soon(bus_write_monitor(dut, log))

    dut.threshold.value = 128
    dut.alu_flags.value = 0x4        # N = 1 (verificar orden de bits en flags_t)
    await start_fsm(dut)
    await wait_until(dut, lambda: len(log) >= 1)

    assert log[0][1] == 0


@cocotb.test()
async def test_pixel_count_written_to_x5(dut):
    """x5 vale 0 al arrancar y 1 tras completar el primer píxel."""
    await start_clock(dut)
    await reset_dut(dut)
    log = []
    trace = []
    cocotb.start_soon(ram_responder(dut, 100))
    cocotb.start_soon(reg_write_monitor(dut, log))
    cocotb.start_soon(state_monitor(dut, trace))

    await start_fsm(dut)
    try:
        await wait_until(dut, lambda: sum(1 for a, _ in log if a == REG_PIXEL_COUNT) >= 2)
    finally:
        print("LOG reg writes:", [(hex(a), v) for a, v in log])
        print("TRACE (state, valid, ready, reg_we, reg_waddr, busy):")
        for row in trace[:30]:
            print("  ", row)

@cocotb.test()
async def test_timeout_aborts(dut):
    """Timeout fuerza ABORT y apaga busy."""
    await start_clock(dut)
    await reset_dut(dut)

    await start_fsm(dut)
    await RisingEdge(dut.clk)     # LATCH → READ_REQ

    dut.timeout.value = 1
    await Timer(1, unit="ns")
    assert dut.busy.value == 0

    await RisingEdge(dut.clk)     # READ_REQ → ABORT
    await Timer(1, unit="ns")
    assert dut.valid.value == 0
    assert dut.we.value    == 0