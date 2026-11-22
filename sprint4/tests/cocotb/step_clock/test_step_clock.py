import json
from pathlib import Path

import cocotb
from cocotb.clock import Clock
from cocotb.triggers import ClockCycles, FallingEdge, RisingEdge, Timer

PERIODO_NS = 20


async def iniciar(dut, modo_step=0):
    cocotb.start_soon(Clock(dut.clk_50, PERIODO_NS, unit="ns").start())
    dut.rst_n.value = 0
    dut.mode_step.value = modo_step
    dut.step_n.value = 1
    dut.vjtag_addr.value = 0
    dut.vjtag_wdata.value = 0
    dut.vjtag_we.value = 0
    dut.vjtag_valid.value = 0
    await ClockCycles(dut.clk_50, 6)
    dut.rst_n.value = 1
    await ClockCycles(dut.clk_50, 6)


class ContadorFlancos:
    def __init__(self, dut):
        self.cuenta = 0
        self.tarea = cocotb.start_soon(self._contar(dut))

    async def _contar(self, dut):
        while True:
            await RisingEdge(dut.sys_clk)
            self.cuenta += 1

    def parar(self):
        self.tarea.cancel()


async def pulsar(dut, ciclos_presionado=1, ciclos_libre=6):
    await FallingEdge(dut.clk_50)
    dut.step_n.value = 0
    await ClockCycles(dut.clk_50, ciclos_presionado)
    dut.step_n.value = 1
    await ClockCycles(dut.clk_50, ciclos_libre)


async def escribir_host(dut, direccion, dato):
    await RisingEdge(dut.sys_clk)
    dut.vjtag_addr.value = direccion
    dut.vjtag_wdata.value = dato
    dut.vjtag_we.value = 1
    dut.vjtag_valid.value = 1
    await RisingEdge(dut.sys_clk)
    while not dut.vjtag_ready.value:
        await RisingEdge(dut.sys_clk)
    dut.vjtag_valid.value = 0
    dut.vjtag_we.value = 0
    await RisingEdge(dut.sys_clk)


def cargar_esperado():
    ruta = Path(__file__).parent.parent / "e2e" / "img_expected.json"
    with open(ruta) as f:
        return json.load(f)


async def esperar_done(dut, max_ciclos):
    for _ in range(max_ciclos):
        await RisingEdge(dut.clk_50)
        if dut.done_flag.value == 1:
            return True
    return False


async def leer_histograma(dut):
    valores = []
    for i in range(256):
        dut.hist_rd_addr.value = i
        await Timer(1, unit="ns")
        valores.append(int(dut.hist_rd_data.value))
    return valores


@cocotb.test()
async def test_modo_automatico_sigue_a_clk50(dut):
    await iniciar(dut, modo_step=0)
    contador = ContadorFlancos(dut)
    await ClockCycles(dut.clk_50, 100)
    contador.parar()
    assert 99 <= contador.cuenta <= 101, f"flancos de sys_clk: {contador.cuenta}"


@cocotb.test()
async def test_paso_a_paso_sin_pulsos_no_hay_flancos(dut):
    await iniciar(dut, modo_step=1)
    contador = ContadorFlancos(dut)
    await ClockCycles(dut.clk_50, 200)
    contador.parar()
    assert contador.cuenta == 0, f"sys_clk avanzo sin pulsacion: {contador.cuenta}"


@cocotb.test()
async def test_una_pulsacion_corta_un_flanco(dut):
    await iniciar(dut, modo_step=1)
    contador = ContadorFlancos(dut)
    await pulsar(dut, ciclos_presionado=1, ciclos_libre=20)
    contador.parar()
    assert contador.cuenta == 1, f"flancos: {contador.cuenta}"


@cocotb.test()
async def test_pulsacion_larga_un_solo_flanco(dut):
    await iniciar(dut, modo_step=1)
    contador = ContadorFlancos(dut)
    await pulsar(dut, ciclos_presionado=500, ciclos_libre=20)
    contador.parar()
    assert contador.cuenta == 1, f"flancos con boton sostenido: {contador.cuenta}"


@cocotb.test()
async def test_n_pulsaciones_n_flancos(dut):
    await iniciar(dut, modo_step=1)
    contador = ContadorFlancos(dut)
    for _ in range(10):
        await pulsar(dut, ciclos_presionado=3, ciclos_libre=6)
    contador.parar()
    assert contador.cuenta == 10, f"flancos: {contador.cuenta}"


@cocotb.test()
async def test_pulsaciones_consecutivas_rapidas(dut):
    await iniciar(dut, modo_step=1)
    contador = ContadorFlancos(dut)
    for _ in range(8):
        await pulsar(dut, ciclos_presionado=1, ciclos_libre=1)
    await ClockCycles(dut.clk_50, 20)
    contador.parar()
    assert contador.cuenta == 8, f"flancos: {contador.cuenta}"


@cocotb.test()
async def test_ancho_del_pulso_y_latencia_del_sincronizador(dut):
    await iniciar(dut, modo_step=1)
    await FallingEdge(dut.clk_50)
    dut.step_n.value = 0
    anchos = 0
    ciclos_hasta_sync = None
    for i in range(1, 12):
        await RisingEdge(dut.clk_50)
        await Timer(1, unit="ns")
        if dut.u_step.step_sync.value == 1 and ciclos_hasta_sync is None:
            ciclos_hasta_sync = i
        if dut.u_step.step_pulse.value == 1:
            anchos += 1
    dut.step_n.value = 1
    assert ciclos_hasta_sync == 2, f"latencia del sincronizador: {ciclos_hasta_sync}"
    assert anchos == 1, f"el pulso duro {anchos} ciclos"


@cocotb.test()
async def test_cpu_congelado_y_avanza_con_pulsaciones(dut):
    expected = cargar_esperado()
    await iniciar(dut, modo_step=0)
    await escribir_host(dut, 0x50010, expected["num_pixels"])
    await escribir_host(dut, 0x5000C, expected["threshold"])
    await escribir_host(dut, 0x50000, 1)
    await ClockCycles(dut.clk_50, 40)

    dut.mode_step.value = 1
    await ClockCycles(dut.clk_50, 6)
    pc_congelado = int(dut.pc_obs.value)
    await ClockCycles(dut.clk_50, 300)
    assert int(dut.pc_obs.value) == pc_congelado, "el PC cambio sin pulsaciones"
    assert dut.busy_flag.value == 1

    cambios = 0
    anterior = pc_congelado
    for _ in range(60):
        await pulsar(dut, ciclos_presionado=2, ciclos_libre=4)
        actual = int(dut.pc_obs.value)
        if actual != anterior:
            cambios += 1
        anterior = actual
    assert cambios > 0, "el PC no avanzo con 60 pulsaciones"
    assert dut.done_flag.value == 0

    dut.mode_step.value = 0
    ok = await esperar_done(dut, 200_000)
    assert ok, "done no subio al volver a modo automatico"

    hist = await leer_histograma(dut)
    assert hist == expected["histogram"], "histograma distinto del esperado"


@cocotb.test()
async def test_sin_start_el_pc_no_se_mueve_con_pulsaciones(dut):
    expected = cargar_esperado()
    await iniciar(dut, modo_step=0)
    await escribir_host(dut, 0x50010, 4)
    await escribir_host(dut, 0x5000C, expected["threshold"])
    dut.mode_step.value = 1
    await ClockCycles(dut.clk_50, 6)
    await FallingEdge(dut.clk_50)
    pcs = []
    for _ in range(40):
        await pulsar(dut, ciclos_presionado=1, ciclos_libre=3)
        pcs.append(int(dut.pc_obs.value))
    assert all(pc % 4 == 0 for pc in pcs), "PC desalineado en paso a paso"
    assert pcs == [0] * 40, "el PC se movio sin start"


ESTADO_FETCH = 0
ESTADO_DECODE = 1
ESTADO_MAXIMO = 10


@cocotb.test()
async def test_dbg_pc_y_estado_siguen_al_cpu_con_cada_pulsacion(dut):
    expected = cargar_esperado()
    await iniciar(dut, modo_step=0)
    await escribir_host(dut, 0x50010, 4)
    await escribir_host(dut, 0x5000C, expected["threshold"])
    await escribir_host(dut, 0x50000, 1)
    dut.mode_step.value = 1
    await ClockCycles(dut.clk_50, 6)

    estados = set()
    pcs = set()
    for _ in range(40):
        await pulsar(dut, ciclos_presionado=2, ciclos_libre=4)
        estado = int(dut.dbg_state.value)
        assert estado == int(dut.u_sys.u_cpu.u_cu.current_state.value), "dbg_state distinto de la FSM"
        assert int(dut.dbg_pc.value) == int(dut.pc_obs.value), "dbg_pc distinto del PC"
        assert estado <= ESTADO_MAXIMO, f"estado fuera de rango: {estado}"
        estados.add(estado)
        pcs.add(int(dut.dbg_pc.value))
    assert ESTADO_FETCH in estados and ESTADO_DECODE in estados, f"estados vistos: {sorted(estados)}"
    assert len(pcs) > 1, "dbg_pc no avanzo con 40 pulsaciones"
