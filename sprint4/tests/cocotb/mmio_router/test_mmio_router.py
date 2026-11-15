import cocotb
from cocotb.triggers import Timer

VJTAG, FETCH, DATA = 0, 1, 2

# Cada subordinado devuelve un rdata distinto para saber de cuál vino la lectura
SUBS = {
    "imem":    0x1111_0001,
    "img_in":  0x2222_0002,
    "img_out": 0x3333_0003,
    "hist":    0x4444_0004,
    "ledr":    0x5555_0005,
    "hex":     0x6666_0006,
    "ctrl":    0x7777_0007,
}


async def setup(dut):
    dut.mgr_valid.value = 0
    dut.mgr_we.value    = 0
    dut.mgr_addr.value  = 0
    dut.mgr_id.value    = VJTAG
    dut.cpu_run.value   = 0
    for name, rdata in SUBS.items():
        getattr(dut, f"{name}_ready").value = 1
        getattr(dut, f"{name}_rdata").value = rdata
    await Timer(1, unit="ns")

async def run_case(dut, mgr, addr, we, cpu_run, expected, allowed):
    """expected: nombre del subordinado esperado, o None si es RAZ/WI.
    allowed: si el subordinado debe recibir valid=1."""
    dut.mgr_id.value    = mgr
    dut.mgr_addr.value  = addr
    dut.mgr_we.value    = we
    dut.cpu_run.value   = cpu_run
    dut.mgr_valid.value = 1
    await Timer(1, unit="ns")

    tag = f"mgr={mgr} addr=0x{addr:05X} we={we} cpu_run={cpu_run}"

    # 1) Solo el subordinado correcto recibe valid y solo si está permitido
    for name in SUBS:
        got = int(getattr(dut, f"{name}_valid").value)
        want = int(allowed and name == expected)
        assert got == want, f"{tag}: {name}_valid={got}, esperado {want}"

    # 2) Nunca se bloquea al manager (todos los subordinados tienen ready=1 aquí)
    assert int(dut.mgr_ready.value) == 1, f"{tag}: mgr_ready=0 (bus bloqueado)"

    # 3) rdata solo tiene significado en lecturas:
    #    lectura permitida -> dato del subordinado; lectura RAZ -> 0
    if not we:
        want_rdata = SUBS[expected] if allowed else 0
        assert int(dut.mgr_rdata.value) == want_rdata, (
            f"{tag}: rdata=0x{int(dut.mgr_rdata.value):08X}, esperado 0x{want_rdata:08X}"
        )

DECODE_CASES = [
    (0x00000, "imem"),    (0x01FFC, "imem"),    (0x02000, None),
    (0x0FFFC, None),      (0x10000, "img_in"),  (0x1FFFC, "img_in"),
    (0x20000, "img_out"), (0x2FFFC, "img_out"),
    (0x30000, "hist"),    (0x303FC, "hist"),    (0x30400, None),
    (0x40000, "ledr"),    (0x40004, "hex"),     (0x40008, None),
    (0x50000, "ctrl"),    (0x5000C, "ctrl"),    (0x50010, "ctrl"),
    (0x50020, None),
    (0x80000000, None),   # bits altos: no debe envolver hacia la imem
]

@cocotb.test()
async def test_decodificacion(dut):
    # El host puede leer todas las regiones mapeadas, así que aísla la decodificación
    await setup(dut)
    for addr, expected in DECODE_CASES:
        await run_case(dut, VJTAG, addr, 0, 0, expected, expected is not None)

# (manager, addr, we, cpu_run, destino, permitido)
PERM_CASES = [
    # RAM instrucciones
    (VJTAG, 0x00000, 1, 0, "imem",    True),   # host carga firmware con CPU inactivo
    (VJTAG, 0x00000, 1, 1, "imem",    False),  # host con CPU corriendo -> WI
    (DATA,  0x00000, 1, 1, None,      False),  # CPU escribe imem -> WI
    (DATA,  0x00000, 0, 1, None,      False),  # CPU lee imem por datos -> RAZ
    (DATA,  0x01FFC, 0, 1, None,      False),  # RAZ en toda la región, no solo la base
    # Imagen de entrada
    (VJTAG, 0x10000, 1, 0, "img_in",  True),
    (DATA,  0x10000, 1, 1, "img_in",  False),
    # Imagen de salida e histograma
    (VJTAG, 0x20000, 1, 0, "img_out", False),
    (DATA,  0x20000, 1, 1, "img_out", True),
    (VJTAG, 0x30000, 1, 0, "hist",    False),
    (DATA,  0x30000, 1, 1, "hist",    True),
    (VJTAG, 0x30000, 0, 0, "hist",    True),   # host sí puede leer el histograma
    # LEDR / HEX: ambos
    (VJTAG, 0x40000, 1, 0, "ledr",    True),
    (DATA,  0x40004, 1, 1, "hex",     True),
    # Registros de control
    (VJTAG, 0x50000, 1, 0, "ctrl",    True),   # host da START
    (DATA,  0x50000, 1, 1, "ctrl",    False),  # CPU no puede darse START
    (DATA,  0x50004, 1, 1, "ctrl",    True),   # CPU escribe done
    (VJTAG, 0x50004, 1, 0, "ctrl",    False),  # host no escribe STATUS
    (VJTAG, 0x5000C, 1, 0, "ctrl",    True),   # host escribe THRESHOLD
    (DATA,  0x5000C, 1, 1, "ctrl",    False),  # CPU no modifica el umbral
    (DATA,  0x5000C, 0, 1, "ctrl",    True),   # CPU sí lo lee
    (VJTAG, 0x50008, 1, 0, "ctrl",    False),  # 0x50008 no está en la Tabla 2 -> WI
    (VJTAG, 0x50014, 1, 0, "ctrl",    False),  # hueco dentro del bloque -> WI
    # Bus de fetch
    (FETCH, 0x00004, 0, 1, "imem",    True),
    (FETCH, 0x10000, 0, 1, None,      False),  # fetch fuera de imem -> RAZ
    (FETCH, 0x50004, 0, 1, None,      False),
]

@cocotb.test()
async def test_permisos(dut):
    await setup(dut)
    for mgr, addr, we, cpu_run, expected, allowed in PERM_CASES:
        await run_case(dut, mgr, addr, we, cpu_run, expected, allowed)

@cocotb.test()
async def test_propaga_stall(dut):
    await setup(dut)
    dut.img_in_ready.value = 0
    dut.mgr_id.value = DATA
    dut.mgr_addr.value = 0x10000
    dut.mgr_we.value = 0
    dut.mgr_valid.value = 1
    await Timer(1, unit="ns")
    assert int(dut.img_in_valid.value) == 1
    assert int(dut.mgr_ready.value) == 0