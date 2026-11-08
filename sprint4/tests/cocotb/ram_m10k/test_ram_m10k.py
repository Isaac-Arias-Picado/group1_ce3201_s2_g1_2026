import cocotb
from cocotb.clock import Clock
from cocotb.triggers import RisingEdge, Timer

DEPTH = 16
INIT = {0: 0xDEADBEEF, 1: 0x00000001, 2: 0xCAFEBABE}


async def tick(dut, n=1):
    for _ in range(n):
        await RisingEdge(dut.clk)
    await Timer(1, unit="ns")


async def setup(dut):
    cocotb.start_soon(Clock(dut.clk, 20, unit="ns").start())
    dut.valid.value = 0
    dut.we.value    = 0
    dut.addr.value  = 0
    dut.wdata.value = 0
    dut.rst_n.value = 0
    await tick(dut, 2)
    dut.rst_n.value = 1
    await tick(dut)


async def write(dut, addr, data):
    dut.addr.value  = addr
    dut.wdata.value = data
    dut.we.value    = 1
    dut.valid.value = 1
    await Timer(1, unit="ns")
    assert int(dut.ready.value) == 1, f"escritura en {addr}: ready no llegó en el mismo ciclo"
    await tick(dut)                   # el flanco escribe el dato
    dut.valid.value = 0
    dut.we.value    = 0


async def read(dut, addr):
    dut.addr.value  = addr
    dut.we.value    = 0
    dut.valid.value = 1
    await Timer(1, unit="ns")
    assert int(dut.ready.value) == 0, f"lectura en {addr}: ready llegó antes de tiempo"
    await tick(dut)                   # la RAM registra mem[addr]
    assert int(dut.ready.value) == 1, f"lectura en {addr}: ready no llegó en el ciclo 1"
    data = int(dut.rdata.value)
    dut.valid.value = 0
    await tick(dut)                   # rd_done vuelve a 0
    return data

@cocotb.test()
async def test_contenido_inicial(dut):
    """1. INIT_FILE carga la memoria."""
    await setup(dut)
    for addr, expected in INIT.items():
        got = await read(dut, addr)
        assert got == expected, f"mem[{addr}] = 0x{got:08X}, esperado 0x{expected:08X}"


@cocotb.test()
async def test_escritura_y_lectura(dut):
    """2. Lo que se escribe se puede leer después."""
    await setup(dut)
    await write(dut, 5, 0x12345678)
    assert await read(dut, 5) == 0x12345678


@cocotb.test()
async def test_latencia_lectura(dut):
    """3. La lectura tarda exactamente 2 ciclos."""
    await setup(dut)
    await write(dut, 6, 0xA5A5A5A5)
    assert await read(dut, 6) == 0xA5A5A5A5


@cocotb.test()
async def test_we_sin_valid_no_escribe(dut):
    """4. we=1 con valid=0 no modifica la memoria."""
    await setup(dut)
    await write(dut, 7, 0x11111111)

    # Escritura prohibida: el router baja valid pero we y wdata siguen en el bus
    dut.addr.value  = 7
    dut.wdata.value = 0xBAD0BAD0
    dut.we.value    = 1
    dut.valid.value = 0
    await tick(dut, 2)
    dut.we.value = 0

    assert await read(dut, 7) == 0x11111111, "la memoria se modificó sin valid"


@cocotb.test()
async def test_lecturas_seguidas(dut):
    """5. Dos lecturas consecutivas sin bajar valid."""
    await setup(dut)
    await write(dut, 8, 0xAAAA0008)
    await write(dut, 9, 0xBBBB0009)

    # Lectura de A
    dut.addr.value  = 8
    dut.we.value    = 0
    dut.valid.value = 1
    await tick(dut)
    assert int(dut.ready.value) == 1
    assert int(dut.rdata.value) == 0xAAAA0008
    await tick(dut)                   # termina la transacción de A

    # Sin bajar valid, se pide B: debe volver a esperar un ciclo
    dut.addr.value = 9
    await Timer(1, unit="ns")
    assert int(dut.ready.value) == 0, "la segunda lectura no esperó su ciclo de latencia"
    await tick(dut)
    assert int(dut.ready.value) == 1
    assert int(dut.rdata.value) == 0xBBBB0009, "la segunda lectura devolvió el dato de la primera"
    dut.valid.value = 0


@cocotb.test()
async def test_ultima_palabra(dut):
    """6. El índice más alto (DEPTH-1) funciona."""
    await setup(dut)
    await write(dut, DEPTH - 1, 0xFFFF000F)
    assert await read(dut, DEPTH - 1) == 0xFFFF000F