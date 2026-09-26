import cocotb
from cocotb.clock import Clock
from cocotb.triggers import RisingEdge, Timer, ClockCycles
from itertools import product

CLK_PERIOD_NS = 10


async def start_clock(dut):
    cocotb.start_soon(Clock(dut.clk, CLK_PERIOD_NS, unit="ns").start())


async def tick(dut):
    await RisingEdge(dut.clk)
    await Timer(1, unit="ns")


async def reset_dut(dut):
    dut.rst_n.value = 0
    dut.write_enable.value = 0
    dut.rd.value = 0
    dut.rs1.value = 0
    dut.rs2.value = 0
    dut.write_data.value = 0
    await ClockCycles(dut.clk, 2)
    dut.rst_n.value = 1
    await tick(dut)


async def write_reg(dut, rd, value):
    dut.rd.value = rd
    dut.write_data.value = value
    dut.write_enable.value = 1
    await tick(dut)
    dut.write_enable.value = 0


async def read_pair(dut, rs1, rs2):
    dut.rs1.value = rs1
    dut.rs2.value = rs2
    await Timer(1, unit="ns")
    return int(dut.read_data1.value), int(dut.read_data2.value)


@cocotb.test()
async def test_reset_all_zero(dut):
    await start_clock(dut)
    await reset_dut(dut)
    for rs1, rs2 in product(range(4), range(4)):
        assert await read_pair(dut, rs1, rs2) == (0, 0)


@cocotb.test()
async def test_all_read_port_combinations(dut):
    """Con valores distintos en x1-x3, las 16 combinaciones de rs1/rs2 devuelven el registro correcto por cada puerto."""
    await start_clock(dut)
    await reset_dut(dut)

    values = [0x0000, 0xAAAA, 0x5555, 0xFFFF]
    for rd in (1, 2, 3):
        await write_reg(dut, rd, values[rd])

    for rs1, rs2 in product(range(4), range(4)):
        got = await read_pair(dut, rs1, rs2)
        assert got == (values[rs1], values[rs2]), (
            f"rs1={rs1}, rs2={rs2}: esperado {values[rs1]:#06x}/{values[rs2]:#06x}, "
            f"obtenido {got[0]:#06x}/{got[1]:#06x}"
        )


@cocotb.test()
async def test_x0_write_ignored_and_isolated(dut):
    """Escribir en x0 no cambia x0 ni ningun otro registro."""
    await start_clock(dut)
    await reset_dut(dut)

    for rd, v in ((1, 0x1111), (2, 0x2222), (3, 0x3333)):
        await write_reg(dut, rd, v)

    await write_reg(dut, 0, 0x1234)

    assert await read_pair(dut, 0, 0) == (0, 0), "x0 debe seguir en 0"
    assert await read_pair(dut, 1, 2) == (0x1111, 0x2222)
    assert await read_pair(dut, 3, 0) == (0x3333, 0)


@cocotb.test()
async def test_no_write_without_enable(dut):
    await start_clock(dut)
    await reset_dut(dut)

    await write_reg(dut, 1, 0xAAAA)
    dut.rd.value = 1
    dut.write_data.value = 0xFFFF
    dut.write_enable.value = 0
    await ClockCycles(dut.clk, 3)
    await Timer(1, unit="ns")

    r1, _ = await read_pair(dut, 1, 0)
    assert r1 == 0xAAAA, "sin write_enable el registro no debe cambiar"


@cocotb.test()
async def test_reset_clears_written_values(dut):
    """El reset limpia registros ya escritos."""
    await start_clock(dut)
    await reset_dut(dut)

    for rd in (1, 2, 3):
        await write_reg(dut, rd, 0xBEEF)

    dut.rst_n.value = 0
    await Timer(1, unit="ns")
    for rs1, rs2 in product(range(4), range(4)):
        assert await read_pair(dut, rs1, rs2) == (0, 0)
    dut.rst_n.value = 1