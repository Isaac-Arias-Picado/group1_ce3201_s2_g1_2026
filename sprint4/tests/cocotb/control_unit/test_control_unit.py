import cocotb
from cocotb.clock import Clock
from cocotb.triggers import RisingEdge, Timer

FETCH     = 0
DECODE    = 1
MEM_ADR   = 2
MEM_READ  = 3
MEM_WB    = 4
MEM_WRITE = 5
EXECUTE   = 6
ALU_WB    = 7
BRANCH    = 8
JUMP      = 9
LUI       = 10

OP_LW    = 0b0000011
OP_SW    = 0b0100011
OP_RTYPE = 0b0110011


async def reset_dut(dut):
    dut.rst_n.value        = 0
    dut.opcode.value       = 0
    dut.funct3.value       = 0
    dut.funct7_bit5.value  = 0   # NUEVO puerto
    dut.i_ready.value      = 1
    dut.d_ready.value      = 1
    await RisingEdge(dut.clk)
    await RisingEdge(dut.clk)
    dut.rst_n.value = 1
    await Timer(1, unit="ns")


async def step_clock(dut, n=1):
    for _ in range(n):
        await RisingEdge(dut.clk)
    await Timer(1, unit="ns")


@cocotb.test()
async def test_reset_state(dut):
    """Al hacer reset, la FSM debe estar en FETCH."""
    cocotb.start_soon(Clock(dut.clk, 10, unit="ns").start())
    await reset_dut(dut)
    assert int(dut.current_state.value) == FETCH


@cocotb.test()
async def test_fetch_stall_instruction(dut):
    """AC 3: Si i_ready=0, la FSM se congela en FETCH."""
    cocotb.start_soon(Clock(dut.clk, 10, unit="ns").start())
    await reset_dut(dut)

    dut.i_ready.value = 0
    await step_clock(dut, 3)
    assert int(dut.current_state.value) == FETCH, "La FSM no debe salir de FETCH si i_ready=0"

    dut.i_ready.value = 1
    await step_clock(dut, 1)
    assert int(dut.current_state.value) == DECODE


@cocotb.test()
async def test_execute_r_type(dut):
    """R-Type: FETCH -> DECODE -> EXECUTE -> ALU_WB -> FETCH."""
    cocotb.start_soon(Clock(dut.clk, 10, unit="ns").start())
    await reset_dut(dut)

    dut.opcode.value = OP_RTYPE
    await step_clock(dut, 1)
    assert int(dut.current_state.value) == DECODE

    await step_clock(dut, 1)
    assert int(dut.current_state.value) == EXECUTE

    await step_clock(dut, 1)
    assert int(dut.current_state.value) == ALU_WB

    await step_clock(dut, 1)
    assert int(dut.current_state.value) == FETCH


@cocotb.test()
async def test_load_data_stall(dut):
    """AC 3: 'lw' se congela en MEM_READ si d_ready=0."""
    cocotb.start_soon(Clock(dut.clk, 10, unit="ns").start())
    await reset_dut(dut)

    dut.opcode.value = OP_LW
    await step_clock(dut, 1)
    assert int(dut.current_state.value) == DECODE

    await step_clock(dut, 1)
    assert int(dut.current_state.value) == MEM_ADR

    await step_clock(dut, 1)
    assert int(dut.current_state.value) == MEM_READ

    dut.d_ready.value = 0
    await step_clock(dut, 3)
    assert int(dut.current_state.value) == MEM_READ, "La FSM debe congelarse en MEM_READ si d_ready=0"

    dut.d_ready.value = 1
    await step_clock(dut, 1)
    assert int(dut.current_state.value) == MEM_WB


@cocotb.test()
async def test_store_data_stall(dut):
    """AC 3: 'sw' se congela en MEM_WRITE si d_ready=0."""
    cocotb.start_soon(Clock(dut.clk, 10, unit="ns").start())
    await reset_dut(dut)

    dut.opcode.value = OP_SW
    await step_clock(dut, 2)
    assert int(dut.current_state.value) == MEM_ADR

    await step_clock(dut, 1)
    assert int(dut.current_state.value) == MEM_WRITE

    dut.d_ready.value = 0
    await step_clock(dut, 3)
    assert int(dut.current_state.value) == MEM_WRITE, "La FSM debe congelarse en MEM_WRITE si d_ready=0"

    dut.d_ready.value = 1
    await step_clock(dut, 1)
    assert int(dut.current_state.value) == FETCH