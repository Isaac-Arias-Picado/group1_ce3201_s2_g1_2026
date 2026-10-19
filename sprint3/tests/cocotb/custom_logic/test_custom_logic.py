import cocotb
from cocotb.clock import Clock
from cocotb.triggers import RisingEdge, Timer

CLK_PERIOD_NS = 20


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


async def run_one_pixel(dut, pixel_value):
    """Simula un ciclo completo de un píxel por el bus ready/valid."""
    # READ_REQ: la FSM presenta addr
    await RisingEdge(dut.clk)
    await Timer(1, unit="ns")
    assert dut.we.value == 0, "READ debe tener we=0"

    # READ_WAIT: RAM responde con el píxel
    dut.ready.value = 1
    dut.rdata.value = pixel_value
    await RisingEdge(dut.clk)
    dut.ready.value = 0
    dut.rdata.value = 0
    await Timer(1, unit="ns")


@cocotb.test()
async def test_idle_until_start(dut):
    """FSM en IDLE hasta que llegue start."""
    await start_clock(dut)
    await reset_dut(dut)

    for _ in range(5):
        await RisingEdge(dut.clk)
    await Timer(1, unit="ns")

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

    # Arrancar
    dut.start.value = 1
    await RisingEdge(dut.clk)
    dut.start.value = 0

    # LATCH: debe escribir x4 con el threshold
    await Timer(1, unit="ns")
    assert dut.reg_we.value    == 1
    assert dut.reg_waddr.value == 4
    assert dut.reg_wdata.value == 200

    # Salir de LATCH
    await RisingEdge(dut.clk)
    await Timer(1, unit="ns")


@cocotb.test()
async def test_pixel_written_to_x3(dut):
    """En WRITE_PIX se escribe el píxel en x3."""
    await start_clock(dut)
    await reset_dut(dut)

    dut.start.value = 1
    await RisingEdge(dut.clk)
    dut.start.value = 0

    # LATCH
    await RisingEdge(dut.clk)
    # READ_REQ → READ_WAIT
    await RisingEdge(dut.clk)
    dut.ready.value = 1
    dut.rdata.value = 180
    await RisingEdge(dut.clk)
    dut.ready.value = 0
    # Ahora en WRITE_PIX
    await Timer(1, unit="ns")

    assert dut.reg_we.value    == 1
    assert dut.reg_waddr.value == 3
    assert dut.reg_wdata.value == 180


@cocotb.test()
async def test_alu_above_threshold(dut):
    """Píxel >= umbral → ALU da N=0 → escribe 255."""
    await start_clock(dut)
    await reset_dut(dut)

    dut.threshold.value = 128
    dut.start.value     = 1
    await RisingEdge(dut.clk)
    dut.start.value = 0

    # LATCH
    await RisingEdge(dut.clk)
    # READ_REQ → READ_WAIT
    await RisingEdge(dut.clk)
    dut.ready.value = 1
    dut.rdata.value = 200
    await RisingEdge(dut.clk)
    dut.ready.value = 0
    # WRITE_PIX → ALU
    await RisingEdge(dut.clk)
    # En ALU: la ALU externa calcula 200 - 128 = 72, N=0
    dut.alu_result.value = 72
    dut.alu_flags.value  = 0  # N = 0
    await RisingEdge(dut.clk)
    await Timer(1, unit="ns")

    # En WRITE_REQ: wdata debe ser 255
    assert dut.we.value    == 1
    assert dut.wdata.value == 255


@cocotb.test()
async def test_alu_below_threshold(dut):
    """Píxel < umbral → ALU da N=1 → escribe 0."""
    await start_clock(dut)
    await reset_dut(dut)

    dut.threshold.value = 128
    dut.start.value     = 1
    await RisingEdge(dut.clk)
    dut.start.value = 0

    # LATCH
    await RisingEdge(dut.clk)
    # READ_REQ → READ_WAIT
    await RisingEdge(dut.clk)
    dut.ready.value = 1
    dut.rdata.value = 50
    await RisingEdge(dut.clk)
    dut.ready.value = 0
    # WRITE_PIX → ALU
    await RisingEdge(dut.clk)
    # En ALU: la ALU externa calcula 50 - 128 = -78, N=1
    dut.alu_result.value = 0xFFFFFFB2  # -78 en 32 bits
    dut.alu_flags.value  = 0x4         # N=1 (bit 2 del struct Zero,Neg,Carry,Ovf)
    await RisingEdge(dut.clk)
    await Timer(1, unit="ns")

    assert dut.we.value    == 1
    assert dut.wdata.value == 0


@cocotb.test()
async def test_pixel_count_written_to_x5(dut):
    """En WRITE_REQ se escribe pixel_idx en x5."""
    await start_clock(dut)
    await reset_dut(dut)

    dut.start.value = 1
    await RisingEdge(dut.clk)
    dut.start.value = 0

    # LATCH
    await RisingEdge(dut.clk)
    # READ_REQ → READ_WAIT
    await RisingEdge(dut.clk)
    dut.ready.value = 1
    dut.rdata.value = 100
    await RisingEdge(dut.clk)
    dut.ready.value = 0
    # WRITE_PIX
    await RisingEdge(dut.clk)
    # ALU
    await RisingEdge(dut.clk)
    # Ahora en WRITE_REQ
    await Timer(1, unit="ns")

    assert dut.reg_we.value    == 1
    assert dut.reg_waddr.value == 5
    assert dut.reg_wdata.value == 0   # pixel_idx = 0 en el primer píxel


@cocotb.test()
async def test_timeout_aborts(dut):
    """Timeout fuerza ABORT y apaga busy."""
    await start_clock(dut)
    await reset_dut(dut)

    dut.start.value = 1
    await RisingEdge(dut.clk)
    dut.start.value = 0

    # LATCH
    await RisingEdge(dut.clk)
    # READ_REQ
    await RisingEdge(dut.clk)
    
    # Forzar timeout
    dut.timeout.value = 1
    await Timer(1, unit="ns")

    # busy cae combinacionalmente
    assert dut.busy.value  == 0
    
    # La FSM necesita un flanco para pasar a ABORT y apagar valid/we
    await RisingEdge(dut.clk)
    await Timer(1, unit="ns")

    assert dut.valid.value == 0
    assert dut.we.value    == 0