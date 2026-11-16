import cocotb
from cocotb.clock import Clock
from cocotb.triggers import RisingEdge, Timer

VJTAG, FETCH, DATA, NONE = 0, 1, 2, 3


async def tick(dut, n=1):
    for _ in range(n):
        await RisingEdge(dut.clk)
    await Timer(1, unit="ns")


async def setup(dut):
    cocotb.start_soon(Clock(dut.clk, 20, unit="ns").start())
    for sig in ("vjtag_valid", "vjtag_we", "data_valid", "data_we",
                "fetch_valid", "bus_ready"):
        getattr(dut, sig).value = 0
    dut.vjtag_addr.value  = 0x40000
    dut.vjtag_wdata.value = 0xAAAA
    dut.data_addr.value   = 0x20000
    dut.data_wdata.value  = 0xBBBB
    dut.fetch_addr.value  = 0x00004
    dut.bus_rdata.value   = 0xCAFE
    dut.rst_n.value = 0
    await tick(dut, 2)
    dut.rst_n.value = 1
    await tick(dut)

@cocotb.test()
async def test_lock_datos_vs_vjtag(dut):
    await setup(dut)

    dut.data_valid.value = 1
    dut.bus_ready.value  = 0
    await tick(dut)
    assert int(dut.bus_mgr_id.value) == DATA

    dut.vjtag_valid.value = 1
    await tick(dut)
    assert int(dut.bus_mgr_id.value) == DATA, "el vJTAG interrumpió una transacción en curso"
    assert int(dut.bus_addr.value)   == 0x20000
    assert int(dut.vjtag_ready.value) == 0

    dut.bus_ready.value = 1
    await Timer(1, unit="ns")
    assert int(dut.data_ready.value) == 1
    await tick(dut)
    dut.data_valid.value = 0

    await Timer(1, unit="ns")
    assert int(dut.bus_mgr_id.value) == VJTAG
    assert int(dut.bus_addr.value)   == 0x40000

@cocotb.test()
async def test_lock_fetch_vs_vjtag(dut):
    await setup(dut)

    dut.fetch_valid.value = 1
    dut.bus_ready.value  = 0
    await tick(dut)
    assert int(dut.bus_mgr_id.value) == FETCH

    dut.vjtag_valid.value = 1
    await tick(dut)
    assert int(dut.bus_mgr_id.value) == FETCH, "el vJTAG interrumpió una transacción en curso"
    assert int(dut.bus_addr.value)   == 0x00004
    assert int(dut.vjtag_ready.value) == 0

    dut.bus_ready.value = 1
    await Timer(1, unit="ns")
    assert int(dut.fetch_ready.value) == 1
    await tick(dut)
    dut.fetch_valid.value = 0

    await Timer(1, unit="ns")
    assert int(dut.bus_mgr_id.value) == VJTAG
    assert int(dut.bus_addr.value)   == 0x40000

@cocotb.test()
async def test_prioridad_vjtag_vs_datos(dut):
    """Caso 4: vJTAG y datos piden en el mismo ciclo -> gana el vJTAG."""
    await setup(dut)
    dut.bus_ready.value   = 1
    dut.vjtag_valid.value = 1
    dut.data_valid.value  = 1
    await Timer(1, unit="ns")
    assert int(dut.bus_mgr_id.value) == VJTAG
    assert int(dut.bus_addr.value)   == 0x40000
    assert int(dut.vjtag_ready.value) == 1
    assert int(dut.data_ready.value)  == 0, "data recibió ready sin tener el bus"


@cocotb.test()
async def test_fetch_no_escribe(dut):
    """Caso 2: el fetch nunca lleva we ni wdata al bus."""
    await setup(dut)
    dut.fetch_valid.value = 1
    await Timer(1, unit="ns")
    assert int(dut.bus_mgr_id.value) == FETCH
    assert int(dut.bus_we.value)     == 0
    assert int(dut.bus_wdata.value)  == 0

async def check_solo(dut, valid_sig, mgr, addr, we, wdata, we_sig=None):
    await setup(dut)
    dut.bus_ready.value = 1
    if we_sig is not None:
        getattr(dut, we_sig).value = 1
    getattr(dut, valid_sig).value = 1
    await Timer(1, unit="ns")

    assert int(dut.bus_valid.value)  == 1
    assert int(dut.bus_mgr_id.value) == mgr
    assert int(dut.bus_addr.value)   == addr
    assert int(dut.bus_we.value)     == we
    assert int(dut.bus_wdata.value)  == wdata

    # ready solo al manager que tiene el bus
    readys = {
        VJTAG: int(dut.vjtag_ready.value),
        DATA:  int(dut.data_ready.value),
        FETCH: int(dut.fetch_ready.value),
    }
    for m, r in readys.items():
        assert r == int(m == mgr), f"ready incorrecto para manager {m}: {r}"

    # rdata llega al manager que pidió
    assert int(dut.bus_rdata.value) == 0xCAFE


@cocotb.test()
async def test_vjtag_solo(dut):
    """Caso 1a: escritura del vJTAG sin competencia."""
    dut.vjtag_we.value = 1
    await check_solo(dut, "vjtag_valid", VJTAG, 0x40000, 1, 0xAAAA, we_sig="vjtag_we")


@cocotb.test()
async def test_datos_solo(dut):
    """Caso 1b: escritura del CPU por el bus de datos sin competencia."""
    dut.data_we.value = 1
    await check_solo(dut, "data_valid", DATA, 0x20000, 1, 0xBBBB, we_sig="data_we")


@cocotb.test()
async def test_fetch_solo(dut):
    """Caso 1c: fetch sin competencia (siempre lectura)."""
    await check_solo(dut, "fetch_valid", FETCH, 0x00004, 0, 0)

@cocotb.test()
async def test_bus_inactivo(dut):
    """Caso 3: ningún manager pide -> bus en reposo, nadie recibe ready."""
    await setup(dut)
    dut.bus_ready.value = 1      # aunque el subordinado diga ready, nadie lo recibe
    await Timer(1, unit="ns")

    assert int(dut.bus_valid.value)  == 0
    assert int(dut.bus_mgr_id.value) == NONE
    assert int(dut.bus_we.value)     == 0
    assert int(dut.vjtag_ready.value) == 0
    assert int(dut.data_ready.value)  == 0
    assert int(dut.fetch_ready.value) == 0

@cocotb.test()
async def test_prioridad_datos_vs_fetch(dut):
    """Caso 7: datos y fetch a la vez"""
    await setup(dut)
    dut.bus_ready.value   = 1
    dut.data_valid.value  = 1
    dut.fetch_valid.value = 1
    await Timer(1, unit="ns")

    assert int(dut.bus_mgr_id.value) == DATA
    assert int(dut.bus_addr.value)   == 0x20000
    assert int(dut.data_ready.value)  == 1
    assert int(dut.fetch_ready.value) == 0