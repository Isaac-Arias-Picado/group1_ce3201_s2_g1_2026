import json
from pathlib import Path

import cocotb
from cocotb.clock import Clock
from cocotb.triggers import RisingEdge, ClockCycles, Timer

# ---------------- Constantes ----------------

IMEM_BASE       = 0x00000
CTRL_ADDR       = 0x50000
THRESHOLD_ADDR  = 0x5000C
IMG_SIZE_ADDR   = 0x50010
CTRL_START      = 1

HIST_BINS       = 256

CLK_PERIOD_NS   = 10
RESET_CYCLES    = 20
SETTLE_CYCLES   = 10

MAX_CYCLES      = 200_000
MAX_CYCLES_STALL = 400_000

STALL_GAP_CYCLES = 5
STALL_CYCLES     = 2

RESTART_THRESHOLD = 64
RESTART_MARGIN_CYCLES = 100

# Estados de la FSM (orden de state_t en cpu_pkg)
ST_FETCH, ST_DECODE, ST_MEM_ADR, ST_MEM_READ = 0, 1, 2, 3

# Opcodes RV32I (cpu_pkg)
OPC_LOAD   = 0b0000011
OPC_STORE  = 0b0100011
OPC_OP     = 0b0110011
OPC_OP_IMM = 0b0010011
OPC_BRANCH = 0b1100011
OPC_JAL    = 0b1101111
OPC_LUI    = 0b0110111
OPCODE_MASK = 0x7F

# Modelo de ciclos por clase de instruccion, sin stalls ni host en el bus.
# La lectura de la RAM tarda 2 ciclos (rd_done) y la escritura y los registros
# de control responden en el mismo ciclo.
#   FETCH 2 + DECODE 1 + EXECUTE 1 + ALU_WB 1
#   FETCH 2 + DECODE 1 + LUI 1
#   FETCH 2 + DECODE 1 + BRANCH 1 (o JUMP 1)
#   FETCH 2 + DECODE 1 + MEM_ADR 1 + MEM_READ 2 + MEM_WB 1 (RAM)
#   FETCH 2 + DECODE 1 + MEM_ADR 1 + MEM_READ 1 + MEM_WB 1 (registros de control)
#   FETCH 2 + DECODE 1 + MEM_ADR 1 + MEM_WRITE 1
CPI_MODEL = {
    "alu": 5, "lui": 4, "branch": 4, "jal": 4,
    "load_ram": 7, "load_ctrl": 6, "store": 5,
}

# Posicion de cada etapa en firmware.s, en instrucciones desde la direccion 0
INSTR_BYTES      = 4
FW_STAGE_A_IDX   = 10
FW_STAGE_B_IDX   = 14
FW_STAGE_C_IDX   = 25
FW_CLOSE_IDX     = 35
FW_HALT_IDX      = 37
CTRL_REGION_BASE = 0x50000

CYCLE_MODEL_PIXELS = (16, 32, 64)
FULL_IMAGE_PIXELS  = 16_384
CPU_CLOCK_HZ       = 50_000_000


# ---------------- Helpers ----------------

async def host_write(dut, addr, data):
    """Simula un write del host vJTAG (misma secuencia que el task Verilog)."""
    await RisingEdge(dut.clk)
    dut.vjtag_addr.value  = addr
    dut.vjtag_wdata.value = data
    dut.vjtag_we.value    = 1
    dut.vjtag_valid.value = 1
    await RisingEdge(dut.clk)
    while not dut.vjtag_ready.value:
        await RisingEdge(dut.clk)
    dut.vjtag_valid.value = 0
    dut.vjtag_we.value    = 0
    await RisingEdge(dut.clk)


async def wait_done(dut, max_cycles=MAX_CYCLES):
    """Espera done_flag=1 o timeout. Devuelve (ok, ciclos)."""
    for c in range(max_cycles):
        await RisingEdge(dut.clk)
        if dut.done_flag.value == 1:
            return True, c
    return False, max_cycles


async def read_mem(dut, rd_addr_handle, rd_data_handle, idx):
    """Lee una palabra de la memoria via los accessors de tb_top."""
    rd_addr_handle.value = idx
    await Timer(1, unit="ns")     # delta para que always_comb propague
    return int(rd_data_handle.value)


async def setup_reset(dut):
    cocotb.start_soon(Clock(dut.clk, CLK_PERIOD_NS, unit="ns").start())
    dut.rst_n.value        = 0
    dut.vjtag_addr.value   = 0
    dut.vjtag_wdata.value  = 0
    dut.vjtag_we.value     = 0
    dut.vjtag_valid.value  = 0
    dut.stall_inject.value = 0
    await ClockCycles(dut.clk, RESET_CYCLES)
    dut.rst_n.value = 1
    await ClockCycles(dut.clk, SETTLE_CYCLES)


async def configure_and_start(dut, num_pixels, threshold):
    await host_write(dut, IMG_SIZE_ADDR, num_pixels)
    await host_write(dut, THRESHOLD_ADDR, threshold)
    await host_write(dut, CTRL_ADDR, CTRL_START)      # START


async def verify_results(dut, expected):
    """Compara HIST[0..255] e IMG_OUT[0..N-1] contra el ground truth."""
    num_pixels = expected["num_pixels"]
    exp_hist   = expected["histogram"]
    exp_bin    = expected["binarized"]

    errors = 0
    for i in range(HIST_BINS):
        got = await read_mem(dut, dut.hist_rd_addr, dut.hist_rd_data, i)
        if got != exp_hist[i]:
            if errors < 5:
                dut._log.error(f"HIST[{i}] = {got}, esperado {exp_hist[i]}")
            errors += 1

    for i in range(num_pixels):
        got = await read_mem(dut, dut.img_out_rd_addr, dut.img_out_rd_data, i)
        if got != exp_bin[i]:
            if errors < 5:
                dut._log.error(f"IMG_OUT[{i}] = {got}, esperado {exp_bin[i]}")
            errors += 1

    assert errors == 0, f"{errors} discrepancias contra el ground truth"


def load_expected():
    here = Path(__file__).parent
    with open(here / "img_expected.json") as f:
        return json.load(f)


# ---------------- Tests ----------------

@cocotb.test()
async def test_e2e_basic(dut):
    """E2E sin stalls: firmware completo, verificación exacta."""
    expected = load_expected()
    await setup_reset(dut)
    await configure_and_start(dut, expected["num_pixels"], expected["threshold"])

    ok, cycles = await wait_done(dut, max_cycles=MAX_CYCLES)
    assert ok, f"timeout: done_flag no subió en {MAX_CYCLES} ciclos"
    dut._log.info(f"Done en {cycles} ciclos")

    await verify_results(dut, expected)
    dut._log.info(f"test_e2e_basic PASS ({expected['num_pixels']} px)")


@cocotb.test()
async def test_e2e_with_stalls(dut):
    """E2E con stall periódico en ambos buses del CPU. Verifica no pérdida de instrucciones."""
    expected = load_expected()
    await setup_reset(dut)
    await configure_and_start(dut, expected["num_pixels"], expected["threshold"])

    # Generador de stalls: cada STALL_GAP_CYCLES ciclos, STALL_CYCLES de stall
    async def stall_gen():
        while True:
            await ClockCycles(dut.clk, STALL_GAP_CYCLES)
            dut.stall_inject.value = 1
            await ClockCycles(dut.clk, STALL_CYCLES)
            dut.stall_inject.value = 0

    stall_task = cocotb.start_soon(stall_gen())

    ok, cycles = await wait_done(dut, max_cycles=MAX_CYCLES_STALL)
    stall_task.cancel()
    dut.stall_inject.value = 0

    assert ok, "timeout con stalls"
    dut._log.info(f"Done con stalls en {cycles} ciclos")

    await verify_results(dut, expected)
    dut._log.info(f"test_e2e_with_stalls PASS ({expected['num_pixels']} px, sin pérdida)")


@cocotb.test()
async def test_e2e_restart(dut):
    """AC 7: un segundo start reinicia el PC y limpia done; start con busy=1 se ignora."""
    expected = load_expected()
    await setup_reset(dut)

    # Primera ejecución
    await configure_and_start(dut, expected["num_pixels"], expected["threshold"])
    ok, first_cycles = await wait_done(dut, max_cycles=MAX_CYCLES)
    assert ok, "timeout en la primera ejecución"
    await verify_results(dut, expected)

    # Segunda ejecución con otro umbral: solo es correcta si el firmware corre desde PC=0
    new_threshold = RESTART_THRESHOLD
    rerun = dict(expected)
    rerun["threshold"] = new_threshold
    rerun["binarized"] = [255 if p >= new_threshold else 0 for p in expected["pixels"]]

    await host_write(dut, THRESHOLD_ADDR, new_threshold)
    await host_write(dut, CTRL_ADDR, CTRL_START)      # START
    assert dut.done_flag.value == 0, "start no limpió STATUS.done"
    assert dut.busy_flag.value == 1, "start no puso busy=1"

    # start a mitad de la ejecución: debe ignorarse (si reiniciara, tardaría bastante más)
    await ClockCycles(dut.clk, first_cycles // 2)
    await host_write(dut, CTRL_ADDR, CTRL_START)
    ok, second_cycles = await wait_done(dut, max_cycles=MAX_CYCLES)
    assert ok, "timeout en la segunda ejecución"
    total = first_cycles // 2 + second_cycles
    assert total < first_cycles + RESTART_MARGIN_CYCLES, (
        f"el start con busy=1 reinició el CPU ({total} ciclos contra {first_cycles})"
    )

    await verify_results(dut, rerun)
    dut._log.info(f"test_e2e_restart PASS (1a: {first_cycles} ciclos, 2a: {total} ciclos)")

# ---------------- Firmware sin histograma ----------------

def load_words(path):
    with open(path) as f:
        return [int(line, 16) for line in f if line.strip()]


async def load_imem(dut, words):
    for index, word in enumerate(words):
        await host_write(dut, IMEM_BASE + INSTR_BYTES * index, word)


@cocotb.test()
async def test_e2e_sin_histograma(dut):
    """El host carga firmware_sin_hist: binariza la imagen y no escribe el histograma."""
    expected = load_expected()
    firmware_dir = Path(__file__).parents[3] / "firmware"
    num_pixels = expected["num_pixels"]
    await setup_reset(dut)
    await load_imem(dut, load_words(firmware_dir / "firmware_sin_hist_pure.hex"))
    for index in range(HIST_BINS):
        dut.dut_inst.u_hist.mem[index].value = 0
    await configure_and_start(dut, num_pixels, expected["threshold"])

    ok, cycles = await wait_done(dut, max_cycles=MAX_CYCLES)
    assert ok, "timeout con firmware_sin_hist"
    assert int(dut.hex_out.value) == INSTR_BYTES * (num_pixels - 1), "HEX final incorrecto"
    await verify_results(dut, dict(expected, histogram=[0] * HIST_BINS))
    dut._log.info(f"firmware_sin_hist: done en {cycles} ciclos")

    # La IMEM conserva su contenido entre pruebas: restaurar el firmware completo
    await load_imem(dut, load_words(firmware_dir / "firmware_pure.hex"))


# ---------------- Modelo de ciclos del firmware ----------------

def predict_stage_cycles(num_pixels, num_high):
    """Ciclos de cada etapa del firmware a partir de CPI_MODEL y del conteo de instrucciones."""
    cpi = CPI_MODEL
    prologue = 5 * cpi["lui"] + 2 * cpi["load_ctrl"] + 3 * cpi["alu"]
    stage_a = HIST_BINS * (2 * cpi["alu"] + cpi["store"] + cpi["branch"])
    stage_b = cpi["alu"] + num_pixels * (
        5 * cpi["alu"] + 2 * cpi["load_ram"] + 2 * cpi["store"] + cpi["branch"])
    stage_c = (cpi["alu"]
               + num_pixels * (4 * cpi["alu"] + cpi["load_ram"] + cpi["store"] + 2 * cpi["branch"])
               + num_high * cpi["alu"])
    close = cpi["alu"] + cpi["store"]
    return {"prologue": prologue, "A": stage_a, "B": stage_b, "C": stage_c, "close": close}


def stage_of(pc):
    index = pc // INSTR_BYTES
    if index < FW_STAGE_A_IDX:
        return "prologue"
    if index < FW_STAGE_B_IDX:
        return "A"
    if index < FW_STAGE_C_IDX:
        return "B"
    if index < FW_CLOSE_IDX:
        return "C"
    return "close"


def classify_instruction(opcode, load_addr):
    if opcode == OPC_LOAD:
        return "load_ctrl" if load_addr >= CTRL_REGION_BASE else "load_ram"
    if opcode in (OPC_OP, OPC_OP_IMM):
        return "alu"
    return {OPC_STORE: "store", OPC_BRANCH: "branch", OPC_JAL: "jal", OPC_LUI: "lui"}[opcode]


async def trace_cycles(dut, samples):
    """Registra por ciclo: valid de fetch del CPU, estado de la FSM, PC, IR y direccion de datos."""
    top = dut.dut_inst
    while True:
        await RisingEdge(dut.clk)
        samples.append((
            int(top.cpu_imem_valid.value),
            int(top.u_cpu.u_cu.current_state.value),
            int(top.u_cpu.u_datapath.pc_reg.value),
            int(top.u_cpu.u_datapath.ir_reg.value),
            int(top.u_cpu.dmem_addr.value),
        ))


def split_instructions(samples):
    """Divide la traza en instrucciones: cada entrada a FETCH abre una nueva."""
    first = next(i for i, s in enumerate(samples) if s[0] == 1)
    starts = [first]
    for i in range(first + 1, len(samples)):
        if samples[i][1] == ST_FETCH and samples[i - 1][1] != ST_FETCH:
            starts.append(i)
    instructions = []
    for begin, end in zip(starts, starts[1:]):
        window = samples[begin:end]
        pc = window[0][2]
        opcode = next(s[3] for s in window if s[1] == ST_DECODE) & OPCODE_MASK
        load_addr = next((s[4] for s in window if s[1] == ST_MEM_READ), 0)
        instructions.append((pc, classify_instruction(opcode, load_addr), end - begin))
    return instructions


@cocotb.test()
async def test_e2e_cycle_model(dut):
    """Valida con simulacion el modelo de ciclos del firmware (CPI por clase y ciclos por etapa)."""
    expected = load_expected()
    await setup_reset(dut)
    threshold = expected["threshold"]
    halt_pc = FW_HALT_IDX * INSTR_BYTES

    for num_pixels in CYCLE_MODEL_PIXELS:
        samples = []
        tracer = cocotb.start_soon(trace_cycles(dut, samples))
        await configure_and_start(dut, num_pixels, threshold)
        ok, _ = await wait_done(dut, max_cycles=MAX_CYCLES)
        await ClockCycles(dut.clk, SETTLE_CYCLES)
        tracer.cancel()
        assert ok, f"timeout con {num_pixels} pixeles"

        instructions = split_instructions(samples)
        executed = [ins for ins in instructions if ins[0] < halt_pc]

        for pc, kind, cycles in executed:
            assert cycles == CPI_MODEL[kind], (
                f"PC {pc:#x} ({kind}): {cycles} ciclos medidos, {CPI_MODEL[kind]} en el modelo")

        measured = {"prologue": 0, "A": 0, "B": 0, "C": 0, "close": 0}
        for pc, _kind, cycles in executed:
            measured[stage_of(pc)] += cycles

        num_high = sum(1 for p in expected["pixels"][:num_pixels] if p >= threshold)
        predicted = predict_stage_cycles(num_pixels, num_high)
        assert measured == predicted, (
            f"N={num_pixels}: medido {measured}, modelo {predicted}")
        dut._log.info(f"N={num_pixels}: {sum(measured.values())} ciclos hasta done, por etapa {measured}")

    for label, num_high in (("todos bajo el umbral", 0), ("todos sobre el umbral", FULL_IMAGE_PIXELS)):
        total = sum(predict_stage_cycles(FULL_IMAGE_PIXELS, num_high).values())
        dut._log.info(
            f"Imagen completa ({label}): {total} ciclos, {total / CPU_CLOCK_HZ * 1e3:.2f} ms a 50 MHz")