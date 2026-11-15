import json
import cocotb
from cocotb.clock import Clock
from cocotb.triggers import RisingEdge, ClockCycles, Timer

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


async def wait_done(dut, max_cycles=200_000):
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
    cocotb.start_soon(Clock(dut.clk, 10, unit="ns").start())
    dut.rst_n.value        = 0
    dut.vjtag_addr.value   = 0
    dut.vjtag_wdata.value  = 0
    dut.vjtag_we.value     = 0
    dut.vjtag_valid.value  = 0
    dut.stall_inject.value = 0
    await ClockCycles(dut.clk, 20)
    dut.rst_n.value = 1
    await ClockCycles(dut.clk, 10)


async def configure_and_start(dut, num_pixels, threshold):
    await host_write(dut, 0x50010, num_pixels)
    await host_write(dut, 0x5000C, threshold)
    await host_write(dut, 0x50000, 1)      # START


async def verify_results(dut, expected):
    """Compara HIST[0..255] e IMG_OUT[0..N-1] contra el ground truth."""
    num_pixels = expected["num_pixels"]
    exp_hist   = expected["histogram"]
    exp_bin    = expected["binarized"]

    errors = 0
    for i in range(256):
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


from pathlib import Path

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

    ok, cycles = await wait_done(dut, max_cycles=200_000)
    assert ok, f"timeout: done_flag no subió en 200k ciclos"
    dut._log.info(f"Done en {cycles} ciclos")

    await verify_results(dut, expected)
    dut._log.info(f"test_e2e_basic PASS ({expected['num_pixels']} px)")


@cocotb.test()
async def test_e2e_with_stalls(dut):
    """E2E con stall periódico en ambos buses del CPU. Verifica no pérdida de instrucciones."""
    expected = load_expected()
    await setup_reset(dut)
    await configure_and_start(dut, expected["num_pixels"], expected["threshold"])

    # Generador de stalls: cada 5 ciclos, 2 ciclos de stall
    async def stall_gen():
        while True:
            await ClockCycles(dut.clk, 5)
            dut.stall_inject.value = 1
            await ClockCycles(dut.clk, 2)
            dut.stall_inject.value = 0

    stall_task = cocotb.start_soon(stall_gen())

    ok, cycles = await wait_done(dut, max_cycles=400_000)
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
    ok, first_cycles = await wait_done(dut, max_cycles=200_000)
    assert ok, "timeout en la primera ejecución"
    await verify_results(dut, expected)

    # Segunda ejecución con otro umbral: solo es correcta si el firmware corre desde PC=0
    new_threshold = 64
    rerun = dict(expected)
    rerun["threshold"] = new_threshold
    rerun["binarized"] = [255 if p >= new_threshold else 0 for p in expected["pixels"]]

    await host_write(dut, 0x5000C, new_threshold)
    await host_write(dut, 0x50000, 1)      # START
    assert dut.done_flag.value == 0, "start no limpió STATUS.done"
    assert dut.busy_flag.value == 1, "start no puso busy=1"

    # start a mitad de la ejecución: debe ignorarse (si reiniciara, tardaría bastante más)
    await ClockCycles(dut.clk, first_cycles // 2)
    await host_write(dut, 0x50000, 1)
    ok, second_cycles = await wait_done(dut, max_cycles=200_000)
    assert ok, "timeout en la segunda ejecución"
    total = first_cycles // 2 + second_cycles
    assert total < first_cycles + 100, (
        f"el start con busy=1 reinició el CPU ({total} ciclos contra {first_cycles})"
    )

    await verify_results(dut, rerun)
    dut._log.info(f"test_e2e_restart PASS (1a: {first_cycles} ciclos, 2a: {total} ciclos)")