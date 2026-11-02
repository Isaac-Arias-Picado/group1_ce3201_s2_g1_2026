import cocotb
from cocotb.clock import Clock
from cocotb.triggers import RisingEdge, Timer

# Mapeo de los estados (deben coincidir con el enum en cpu_pkg.sv)
FETCH    = 0
DECODE   = 1
MEM_ADR  = 2
MEM_READ = 3
MEM_WB   = 4
MEM_WRITE= 5
EXECUTE  = 6
ALU_WB   = 7
BRANCH   = 8
JUMP     = 9
LUI      = 10

# Opcodes RV32I
OP_LW    = 0b0000011
OP_SW    = 0b0100011
OP_RTYPE = 0b0110011

async def reset_dut(dut):
    dut.rst_n.value = 0
    dut.opcode.value = 0
    dut.funct3.value = 0
    dut.zero.value = 0
    dut.i_ready.value = 1
    dut.d_ready.value = 1
    await RisingEdge(dut.clk)
    await RisingEdge(dut.clk)
    dut.rst_n.value = 1
    # NO avanzamos el reloj aquí para que la FSM se quede en FETCH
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
    """AC 3: Si el bus de instrucciones no está listo (i_ready=0), la FSM se congela en FETCH."""
    cocotb.start_soon(Clock(dut.clk, 10, unit="ns").start())
    await reset_dut(dut)

    dut.i_ready.value = 0
    await step_clock(dut, 3) # Avanzar 3 ciclos
    assert int(dut.current_state.value) == FETCH, "La FSM no debe salir de FETCH si i_ready=0"

    dut.i_ready.value = 1
    await step_clock(dut, 1)
    assert int(dut.current_state.value) == DECODE, "La FSM debe avanzar a DECODE al quitar el stall"

@cocotb.test()
async def test_execute_r_type(dut):
    """Ruta normal para una instrucción R-Type: FETCH -> DECODE -> EXECUTE -> ALU_WB -> FETCH."""
    cocotb.start_soon(Clock(dut.clk, 10, unit="ns").start())
    await reset_dut(dut)

    dut.opcode.value = OP_RTYPE
    await step_clock(dut, 1) # FETCH -> DECODE
    assert int(dut.current_state.value) == DECODE

    await step_clock(dut, 1) # DECODE -> EXECUTE
    assert int(dut.current_state.value) == EXECUTE

    await step_clock(dut, 1) # EXECUTE -> ALU_WB
    assert int(dut.current_state.value) == ALU_WB

    await step_clock(dut, 1) # ALU_WB -> FETCH
    assert int(dut.current_state.value) == FETCH

@cocotb.test()
async def test_load_data_stall(dut):
    """AC 3: Una instrucción 'lw' debe congelarse en MEM_READ si d_ready=0."""
    cocotb.start_soon(Clock(dut.clk, 10, unit="ns").start())
    await reset_dut(dut)

    dut.opcode.value = OP_LW
    await step_clock(dut, 1) # FETCH -> DECODE
    assert int(dut.current_state.value) == DECODE
    
    await step_clock(dut, 1) # DECODE -> MEM_ADR
    assert int(dut.current_state.value) == MEM_ADR

    await step_clock(dut, 1) # MEM_ADR -> MEM_READ
    assert int(dut.current_state.value) == MEM_READ

    # Inyectamos Stall en el bus de datos
    dut.d_ready.value = 0
    await step_clock(dut, 3)
    assert int(dut.current_state.value) == MEM_READ, "La FSM debe congelarse en MEM_READ si d_ready=0"

    dut.d_ready.value = 1
    await step_clock(dut, 1)
    assert int(dut.current_state.value) == MEM_WB, "Al quitar el stall, debe avanzar a MEM_WB"

@cocotb.test()
async def test_store_data_stall(dut):
    """AC 3: Una instrucción 'sw' debe congelarse en MEM_WRITE si d_ready=0."""
    cocotb.start_soon(Clock(dut.clk, 10, unit="ns").start())
    await reset_dut(dut)

    dut.opcode.value = OP_SW
    await step_clock(dut, 2) # FETCH -> DECODE -> MEM_ADR
    assert int(dut.current_state.value) == MEM_ADR

    await step_clock(dut, 1) # MEM_ADR -> MEM_WRITE
    assert int(dut.current_state.value) == MEM_WRITE

    # Inyectamos Stall
    dut.d_ready.value = 0
    await step_clock(dut, 3)
    assert int(dut.current_state.value) == MEM_WRITE, "La FSM debe congelarse en MEM_WRITE si d_ready=0"

    dut.d_ready.value = 1
    await step_clock(dut, 1)
    assert int(dut.current_state.value) == FETCH, "Al quitar el stall, debe volver a FETCH"