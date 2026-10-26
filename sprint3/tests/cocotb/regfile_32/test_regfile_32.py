import cocotb
from cocotb.clock import Clock
from cocotb.triggers import RisingEdge, ReadOnly, Timer

CLK_PERIOD_NS = 20


async def start_clock(dut):
    cocotb.start_soon(Clock(dut.clk, CLK_PERIOD_NS, unit="ns").start())


async def reset_dut(dut):
    dut.rst_n.value       = 0
    dut.mmio_valid.value  = 0
    dut.mmio_we.value     = 0
    dut.mmio_addr.value   = 0
    dut.mmio_wdata.value  = 0
    dut.rs1_idx.value     = 0
    dut.rs2_idx.value     = 0
    dut.fsm_we.value      = 0
    dut.fsm_waddr.value   = 0
    dut.fsm_wdata.value   = 0
    for _ in range(3):
        await RisingEdge(dut.clk)
    dut.rst_n.value = 1
    await RisingEdge(dut.clk)


async def write_reg(dut, idx, value):
    """Escribe value en reg[idx] vía MMIO."""
    dut.mmio_valid.value = 1
    dut.mmio_we.value    = 1
    dut.mmio_addr.value  = idx << 2
    dut.mmio_wdata.value = value
    await RisingEdge(dut.clk)
    dut.mmio_valid.value = 0
    dut.mmio_we.value    = 0


async def fsm_write_reg(dut, idx, value):
    """Escribe value en reg[idx] desde la FSM (un ciclo)."""
    dut.fsm_waddr.value = idx
    dut.fsm_wdata.value = value
    dut.fsm_we.value    = 1
    await RisingEdge(dut.clk)
    dut.fsm_we.value    = 0


@cocotb.test()
async def test_x0_zero(dut):
    """AC 4: x0 siempre 0, escritura ignorada."""
    await start_clock(dut)
    await reset_dut(dut)

    await write_reg(dut, 0, 0xDEADBEEF)
    dut.rs1_idx.value = 0
    await Timer(1, unit="ns")
    assert dut.rs1_data.value == 0, "x0 debe estar cableado a 0"

    dut.mmio_valid.value = 1
    dut.mmio_we.value    = 0
    dut.mmio_addr.value  = 0
    await Timer(1, unit="ns")
    assert dut.mmio_rdata.value == 0, "lectura de x0 debe ser 0"


@cocotb.test()
async def test_write_read(dut):
    """Escribe y lee x1..x31."""
    await start_clock(dut)
    await reset_dut(dut)

    await write_reg(dut, 1, 0x11111111)
    await write_reg(dut, 2, 0x22222222)
    await write_reg(dut, 31, 0xFFFFFFFF)

    dut.rs1_idx.value = 1
    dut.rs2_idx.value = 2
    await Timer(1, unit="ns")
    assert dut.rs1_data.value == 0x11111111
    assert dut.rs2_data.value == 0x22222222

    dut.rs1_idx.value = 31
    await Timer(1, unit="ns")
    assert dut.rs1_data.value == 0xFFFFFFFF


@cocotb.test()
async def test_mmio_read(dut):
    """Lectura MMIO directa."""
    await start_clock(dut)
    await reset_dut(dut)

    await write_reg(dut, 5, 0x55AA55AA)

    dut.mmio_valid.value = 1
    dut.mmio_we.value    = 0
    dut.mmio_addr.value  = 5 << 2
    await Timer(1, unit="ns")
    assert dut.mmio_rdata.value == 0x55AA55AA
    assert dut.mmio_ready.value == 1


@cocotb.test()
async def test_fsm_write_read(dut):
    """La FSM escribe un registro y el host lo lee por rs1."""
    await start_clock(dut)
    await reset_dut(dut)

    await fsm_write_reg(dut, 3, 0x00001234)
    dut.rs1_idx.value = 3
    await Timer(1, unit="ns")
    assert dut.rs1_data.value == 0x00001234, "la FSM debe poder escribir x3"


@cocotb.test()
async def test_fsm_write_does_not_touch_other_regs(dut):
    """Una escritura de la FSM no altera otros registros."""
    await start_clock(dut)
    await reset_dut(dut)

    await write_reg(dut, 7, 0x77777777)
    await fsm_write_reg(dut, 4, 0x44444444)

    dut.rs1_idx.value = 7
    await Timer(1, unit="ns")
    assert dut.rs1_data.value == 0x77777777, "x7 corrompido por escritura de la FSM a x4"


@cocotb.test()
async def test_mmio_write_stalls_during_fsm_write(dut):
    """Con la FSM escribiendo, una escritura MMIO se detiene (ready=0) y no toca el dato de la FSM."""
    await start_clock(dut)
    await reset_dut(dut)

    # La FSM y el host intentan escribir a la vez, a registros distintos
    dut.fsm_waddr.value  = 3
    dut.fsm_wdata.value  = 0x00001234
    dut.fsm_we.value     = 1
    dut.mmio_valid.value = 1
    dut.mmio_we.value    = 1
    dut.mmio_addr.value  = 7 << 2
    dut.mmio_wdata.value = 0x00009999
    await Timer(1, unit="ns")
    assert dut.mmio_ready.value == 0, "la escritura MMIO debe detenerse mientras la FSM escribe"

    await RisingEdge(dut.clk)   # la FSM escribe x3 en este flanco
    dut.rs1_idx.value = 3
    await Timer(1, unit="ns")
    assert dut.rs1_data.value == 0x00001234, "x3 debe recibir el dato de la FSM"

    dut.rs1_idx.value = 7
    await Timer(1, unit="ns")
    assert dut.rs1_data.value == 0, "x7 no debe escribirse mientras la FSM tiene el banco"

    # La FSM suelta el banco: el host completa su escritura
    dut.fsm_we.value = 0
    await Timer(1, unit="ns")
    assert dut.mmio_ready.value == 1, "ready debe volver a 1 al liberar la FSM"
    await RisingEdge(dut.clk)
    dut.mmio_valid.value = 0
    dut.mmio_we.value    = 0

    await Timer(1, unit="ns")
    assert dut.rs1_data.value == 0x00009999, "x7 debe recibir la escritura MMIO tras el stall"
    dut.rs1_idx.value = 3
    await Timer(1, unit="ns")
    assert dut.rs1_data.value == 0x00001234, "x3 no debe alterarse al completar el host"


@cocotb.test()
async def test_mmio_read_not_stalled_by_fsm(dut):
    """Las lecturas MMIO no se detienen mientras la FSM escribe."""
    await start_clock(dut)
    await reset_dut(dut)

    await write_reg(dut, 5, 0x55AA55AA)

    dut.fsm_waddr.value  = 4
    dut.fsm_wdata.value  = 0x0000FFFF
    dut.fsm_we.value     = 1
    dut.mmio_valid.value = 1
    dut.mmio_we.value    = 0
    dut.mmio_addr.value  = 5 << 2
    await Timer(1, unit="ns")
    assert dut.mmio_ready.value == 1, "las lecturas no deben detenerse"
    assert dut.mmio_rdata.value == 0x55AA55AA, "lectura de x5 con la FSM activa"
