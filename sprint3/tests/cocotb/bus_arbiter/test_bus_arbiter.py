import cocotb
from cocotb.clock import Clock
from cocotb.triggers import RisingEdge, ReadOnly, Timer

CLK_PERIOD_NS = 20


async def start_clock(dut):
    cocotb.start_soon(Clock(dut.clk, CLK_PERIOD_NS, unit="ns").start())


async def reset_dut(dut):
    dut.rst_n.value        = 0
    dut.vjtag_valid.value  = 0
    dut.vjtag_we.value     = 0
    dut.vjtag_addr.value   = 0
    dut.vjtag_wdata.value  = 0
    dut.fsm_valid.value    = 0
    dut.fsm_we.value       = 0
    dut.fsm_addr.value     = 0
    dut.fsm_wdata.value    = 0
    dut.fsm_block.value    = 0
    dut.bus_ready.value    = 1
    dut.bus_rdata.value    = 0
    for _ in range(3):
        await RisingEdge(dut.clk)
    dut.rst_n.value = 1
    await RisingEdge(dut.clk)


@cocotb.test()
async def test_vjtag_alone(dut):
    """vJTAG solo obtiene grant."""
    await start_clock(dut)
    await reset_dut(dut)

    dut.vjtag_valid.value = 1
    dut.vjtag_addr.value  = 0x100
    dut.vjtag_wdata.value = 0xAA
    dut.vjtag_we.value    = 1
    await Timer(1, unit="ns")

    assert dut.vjtag_ready.value == 1
    assert dut.bus_valid.value   == 1
    assert dut.bus_addr.value    == 0x100
    assert dut.bus_wdata.value   == 0xAA
    assert dut.bus_we.value      == 1
    assert dut.fsm_ready.value   == 0


@cocotb.test()
async def test_fsm_alone(dut):
    """FSM solo obtiene grant."""
    await start_clock(dut)
    await reset_dut(dut)

    dut.fsm_valid.value = 1
    dut.fsm_addr.value  = 0x200
    dut.fsm_wdata.value = 0xBB
    dut.fsm_we.value    = 0
    await Timer(1, unit="ns")

    assert dut.fsm_ready.value   == 1
    assert dut.bus_valid.value   == 1
    assert dut.bus_addr.value    == 0x200
    assert dut.vjtag_ready.value == 0


@cocotb.test()
async def test_priority_vjtag(dut):
    """AC 2: vJTAG gana cuando ambos tienen valid=1."""
    await start_clock(dut)
    await reset_dut(dut)

    dut.vjtag_valid.value = 1
    dut.vjtag_addr.value  = 0x111
    dut.fsm_valid.value   = 1
    dut.fsm_addr.value    = 0x222
    await Timer(1, unit="ns")

    assert dut.vjtag_ready.value == 1
    assert dut.fsm_ready.value   == 0
    assert dut.bus_addr.value    == 0x111


@cocotb.test()
async def test_backpressure(dut):
    """AC 1: bus_ready=0 congela a todos."""
    await start_clock(dut)
    await reset_dut(dut)

    dut.vjtag_valid.value = 1
    dut.vjtag_addr.value  = 0x100
    dut.bus_ready.value   = 0
    await Timer(1, unit="ns")

    assert dut.vjtag_ready.value == 0
    assert dut.fsm_ready.value   == 0


@cocotb.test()
async def test_fsm_block(dut):
    """fsm_block=1 (timeout) impide grant a FSM pero no a vJTAG."""
    await start_clock(dut)
    await reset_dut(dut)

    dut.fsm_block.value = 1
    dut.fsm_valid.value = 1
    dut.fsm_addr.value  = 0x300
    await Timer(1, unit="ns")
    assert dut.fsm_ready.value == 0
    assert dut.bus_valid.value == 0

    await RisingEdge(dut.clk)

    dut.vjtag_valid.value = 1
    dut.vjtag_addr.value  = 0x400
    await Timer(1, unit="ns")
    assert dut.vjtag_ready.value == 1
    assert dut.bus_addr.value    == 0x400


@cocotb.test()
async def test_fsm_locked(dut):
    """Una transacción FSM en vuelo impide que vJTAG la interrumpa."""
    await start_clock(dut)
    await reset_dut(dut)

    dut.fsm_valid.value = 1
    dut.fsm_addr.value  = 0x500
    dut.bus_ready.value = 0
    await RisingEdge(dut.clk)

    dut.vjtag_valid.value = 1
    dut.vjtag_addr.value  = 0x600
    await Timer(1, unit="ns")
    assert dut.vjtag_ready.value == 0, "vJTAG no debe ganar con fsm_locked"
    assert dut.bus_addr.value    == 0x500, "el bus sigue sirviendo a FSM"

    await RisingEdge(dut.clk)
    dut.bus_ready.value = 1
    dut.fsm_valid.value = 0
    await RisingEdge(dut.clk)
    await Timer(1, unit="ns")
    assert dut.vjtag_ready.value == 1, "vJTAG debe ganar tras liberar FSM"