import cocotb
from cocotb.clock import Clock
from cocotb.triggers import RisingEdge, Timer

CLK_PERIOD_NS = 20


async def start_clock(dut):
    cocotb.start_soon(Clock(dut.clk, CLK_PERIOD_NS, unit="ns").start())


async def reset_dut(dut):
    dut.rst_n.value         = 0
    dut.a_valid.value       = 0
    dut.a_we.value          = 0
    dut.a_addr.value        = 0
    dut.a_wdata.value       = 0
    dut.b_we.value          = 0
    dut.b_waddr_raddr.value = 0
    dut.b_wdata.value       = 0
    for _ in range(3):
        await RisingEdge(dut.clk)
    dut.rst_n.value = 1
    await RisingEdge(dut.clk)
    await Timer(1, unit="ns")


@cocotb.test()
async def test_write_read_a(dut):
    """Escribe por puerto A y lee por puerto A."""
    await start_clock(dut)
    await reset_dut(dut)

    # ---- Write ----
    dut.a_valid.value = 1
    dut.a_we.value    = 1
    dut.a_addr.value  = 0x0004
    dut.a_wdata.value = 0xCAFEBABE
    await Timer(1, unit="ns")
    # En el ciclo actual, a_ready combinacional debe ser 1
    assert dut.a_ready.value == 1, "write debe tener ready=1 en el mismo ciclo"

    await RisingEdge(dut.clk)
    dut.a_valid.value = 0
    dut.a_we.value    = 0
    await RisingEdge(dut.clk)
    await Timer(1, unit="ns")

    # ---- Read ----
    dut.a_valid.value = 1
    dut.a_we.value    = 0
    dut.a_addr.value  = 0x0004
    await Timer(1, unit="ns")
    # Primer ciclo de lectura: a_rd_done todavía 0 → ready=0
    assert dut.a_ready.value == 0, "primer ciclo de lectura ready=0"

    await RisingEdge(dut.clk)
    await Timer(1, unit="ns")
    # Segundo ciclo: a_rd_done=1 → ready=1, dato disponible
    assert dut.a_ready.value == 1, "segundo ciclo de lectura ready=1"
    assert dut.a_rdata.value == 0xCAFEBABE

    dut.a_valid.value = 0
    await RisingEdge(dut.clk)


@cocotb.test()
async def test_port_b_write(dut):
    """Puerto B escribe independientemente."""
    await start_clock(dut)
    await reset_dut(dut)

    dut.b_we.value          = 1
    dut.b_waddr_raddr.value = 5
    dut.b_wdata.value       = 0x12345678
    await RisingEdge(dut.clk)

    dut.b_we.value = 0
    await RisingEdge(dut.clk)
    await Timer(1, unit="ns")
    assert dut.b_rdata.value == 0x12345678