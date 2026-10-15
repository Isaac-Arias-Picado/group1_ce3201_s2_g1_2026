import cocotb
from cocotb.triggers import Timer


async def setup(dut):
    """Inicializa todas las entradas del DUT a 0."""
    dut.mgr_valid.value  = 0
    dut.mgr_we.value     = 0
    dut.mgr_addr.value   = 0
    dut.mgr_wdata.value  = 0
    dut.ram_ready.value  = 1
    dut.ram_rdata.value  = 0x1111
    dut.regs_ready.value = 1
    dut.regs_rdata.value = 0x2222
    dut.ledr_ready.value = 1
    dut.ledr_rdata.value = 0
    dut.hex_ready.value  = 1
    dut.hex_rdata.value  = 0
    dut.ctrl_ready.value = 1
    dut.ctrl_rdata.value = 0x3333
    await Timer(1, unit="ns")


@cocotb.test()
async def test_ram_range(dut):
    await setup(dut)

    dut.mgr_valid.value = 1
    dut.mgr_addr.value  = 0x00010
    await Timer(1, unit="ns")

    assert dut.ram_valid.value  == 1
    assert dut.regs_valid.value == 0
    assert dut.ledr_valid.value == 0
    assert dut.hex_valid.value  == 0
    assert dut.ctrl_valid.value == 0
    assert dut.mgr_ready.value  == 1
    assert dut.mgr_rdata.value  == 0x1111


@cocotb.test()
async def test_regfile_range(dut):
    await setup(dut)

    dut.mgr_valid.value = 1
    dut.mgr_addr.value  = 0x20004
    await Timer(1, unit="ns")

    assert dut.regs_valid.value == 1
    assert dut.ram_valid.value  == 0
    assert dut.mgr_rdata.value  == 0x2222


@cocotb.test()
async def test_ledr_hex(dut):
    await setup(dut)
    dut.mgr_valid.value = 1

    dut.mgr_addr.value = 0x30000
    await Timer(1, unit="ns")
    assert dut.ledr_valid.value == 1

    dut.mgr_addr.value = 0x30004
    await Timer(1, unit="ns")
    assert dut.hex_valid.value == 1


@cocotb.test()
async def test_ctrl_range(dut):
    await setup(dut)

    dut.mgr_valid.value = 1
    dut.mgr_addr.value  = 0x40008
    await Timer(1, unit="ns")

    assert dut.ctrl_valid.value == 1
    assert dut.mgr_rdata.value  == 0x3333


@cocotb.test()
async def test_raz(dut):
    """AC 7: lectura a dirección no mapeada devuelve 0 y ready=1."""
    await setup(dut)

    dut.mgr_valid.value = 1
    dut.mgr_we.value    = 0
    dut.mgr_addr.value  = 0xDEADBEEF
    await Timer(1, unit="ns")

    assert dut.mgr_ready.value  == 1
    assert dut.mgr_rdata.value  == 0
    assert dut.ram_valid.value  == 0
    assert dut.regs_valid.value == 0
    assert dut.ctrl_valid.value == 0
    assert dut.ledr_valid.value == 0
    assert dut.hex_valid.value  == 0


@cocotb.test()
async def test_wi(dut):
    """AC 7: escritura a dirección no mapeada se descarta."""
    await setup(dut)

    dut.mgr_valid.value = 1
    dut.mgr_we.value    = 1
    dut.mgr_wdata.value = 0xAAAA
    dut.mgr_addr.value  = 0xCAFEBABE
    await Timer(1, unit="ns")

    assert dut.mgr_ready.value  == 1
    assert dut.ram_valid.value  == 0
    assert dut.regs_valid.value == 0
    assert dut.ctrl_valid.value == 0


@cocotb.test()
async def test_boundaries(dut):
    """Verifica límites exactos de cada rango."""
    await setup(dut)
    dut.mgr_valid.value = 1

    checks = [
        (0x00000, "ram_valid"),
        (0x1FFFF, "ram_valid"),
        (0x20000, "regs_valid"),
        (0x2007C, "regs_valid"),
        (0x30000, "ledr_valid"),
        (0x30004, "hex_valid"),
        (0x40000, "ctrl_valid"),
        (0x4000C, "ctrl_valid"),
    ]
    for addr, sig in checks:
        dut.mgr_addr.value = addr
        await Timer(1, unit="ns")
        assert getattr(dut, sig).value == 1, f"addr {hex(addr)} debe activar {sig}"