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