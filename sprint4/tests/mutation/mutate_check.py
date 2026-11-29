"""Validacion de los testbenches por mutacion.

Aplica un fallo puntual al RTL (sobre una copia temporal del proyecto), corre la
suite que debe detectarlo y comprueba que alguna prueba falle. Una mutacion que
sobrevive indica una prueba que no verifica lo que declara.

Mutaciones descartadas por equivalentes: quitar imem_ready de la escritura del IR o
dmem_ready del latch de lectura no cambia el comportamiento, porque la FSM mantiene
ir_write (o permanece en MEM_READ) hasta que llega ready y la ultima escritura es la
valida. Las mutaciones M03 y M12 atacan en cambio la espera de ready en la FSM y en el
PC, que si alteran la ejecucion bajo stall.

Limitacion conocida del modelo de stall: stall_inject anula ready hacia el maestro pero
la RAM sigue recibiendo valid y escribe en el primer ciclo. Por eso una FSM que salga de
MEM_WRITE sin esperar dmem_ready no se detecta con el E2E; hacerlo exigiria que stall_inject
tambien retenga valid hacia el esclavo.

Uso (desde Linux o WSL, con cocotb y Verilator disponibles):
    python3 mutate_check.py            # todas las mutaciones
    python3 mutate_check.py M03 M07    # solo las indicadas
"""

import re
import shutil
import subprocess
import sys
import tempfile
from pathlib import Path

REPO_ROOT = Path(__file__).resolve().parents[3]
COCOTB_REL = Path("sprint4/tests/cocotb")
SUITE_TIMEOUT_S = 900
IGNORED_NAMES = ("sim_build", "results", "__pycache__", "work", ".git", ".pytest_cache")
IGNORED_SUFFIXES = (".wlf", ".vcd", ".fst")

COMPILE_ERROR_RE = re.compile(r"%Error|error:|syntax error", re.IGNORECASE)
FAIL_COUNT_RE = re.compile(r"FAIL=(\d+)")

# (id, archivo relativo al repo, texto original, texto mutado, suite, descripcion)
MUTATIONS = [
    ("M01", "sprint4/src/datapath.sv",
     "F3_BEQ:  branch_taken = zero;",
     "F3_BEQ:  branch_taken = ~zero;",
     "rv32i_prof", "BEQ con la condicion invertida"),
    ("M02", "sprint4/src/datapath.sv",
     "F3_BGE:  branch_taken = zero;",
     "F3_BGE:  branch_taken = ~zero;",
     "rv32i_prof", "BGE con la condicion invertida"),
    ("M03", "sprint4/src/control_unit.sv",
     "if (i_ready) next_state = DECODE;",
     "next_state = DECODE;",
     "e2e", "la FSM sale de FETCH sin esperar imem_ready (se pierde la instruccion bajo stall)"),
    ("M12", "sprint4/src/datapath.sv",
     "ctrl.pc_write && (!ctrl.mem_write || dmem_ready)",
     "ctrl.pc_write",
     "e2e", "el PC avanza mientras una escritura espera dmem_ready"),
    ("M05", "sprint4/src/bus_arbiter.sv",
     "locked <= bus_valid & ~bus_ready;",
     "locked <= 1'b0;",
     "bus_arbiter", "el arbitro no mantiene el lock de la transaccion en curso"),
    ("M06", "sprint4/src/mmio_router.sv",
     "(mgr_id == MGR_DATA) && (target_raw == T_IMEM)",
     "(mgr_id == MGR_DATA) && (target_raw == T_NONE)",
     "mmio_router", "el CPU puede acceder a la RAM de instrucciones por el bus de datos"),
    ("M07", "sprint4/src/mmio_router.sv",
     "CREG_THRESHOLD:  ctrl_wr_allowed = is_host;",
     "CREG_THRESHOLD:  ctrl_wr_allowed = is_host | is_cpu;",
     "mmio_router", "el CPU puede escribir THRESHOLD (debe ser solo lectura)"),
    ("M08", "sprint4/src/system_top.sv",
     "cpu_rst_q <= start_pulse | soft_reset_pulse;",
     "cpu_rst_q <= soft_reset_pulse;",
     "e2e", "start no reinicia el PC del CPU"),
    ("M09", "sprint4/src/control_regs_rv32i.sv",
     "wdata[CTRL_START_BIT] && !busy;",
     "wdata[CTRL_START_BIT];",
     "e2e", "start se acepta con busy = 1"),
    ("M10", "sprint4/src/alu_rv32i.sv",
     "($signed(src_a) < $signed(src_b))",
     "(src_a < src_b)",
     "alu", "SLT compara sin signo"),
    ("M11", "sprint1/src/alu.sv",
     "result = $signed(src_a) >>> src_b[$clog2(WIDTH)-1:0];",
     "result = src_a >> src_b[$clog2(WIDTH)-1:0];",
     "alu", "SRA no conserva el signo"),
    ("M13", "sprint4/src/cpu_step_adapter.sv",
     "assign capture = bus_valid & bus_ready & ~cpu_ce;",
     "assign capture = 1'b0;",
     "step_clock", "el adaptador no retiene la respuesta del bus con el CPU pausado"),
]


def copy_project(destination):
    def ignore(_directory, names):
        return [n for n in names if n in IGNORED_NAMES or n.endswith(IGNORED_SUFFIXES)]

    for folder in ("sprint1", "sprint2", "sprint3", "sprint4"):
        shutil.copytree(REPO_ROOT / folder, destination / folder, ignore=ignore)


def run_suite(project, suite):
    cocotb_dir = project / COCOTB_REL
    subprocess.run(["make", "-C", str(cocotb_dir), "clean"],
                   capture_output=True, text=True, check=False)
    result = subprocess.run(["make", "-C", str(cocotb_dir), suite],
                            capture_output=True, text=True, check=False,
                            timeout=SUITE_TIMEOUT_S)
    output = result.stdout + result.stderr
    failed = sum(int(n) for n in FAIL_COUNT_RE.findall(output))
    return result.returncode, failed, output


def classify(returncode, failed, output):
    if COMPILE_ERROR_RE.search(output) and failed == 0:
        return "INVALIDA"
    if returncode != 0 or failed > 0:
        return "DETECTADA"
    return "SOBREVIVE"


def apply_mutation(project, relpath, original, mutated):
    target = project / relpath
    text = target.read_text(encoding="utf-8")
    if text.count(original) != 1:
        raise ValueError(f"{relpath}: el texto original aparece {text.count(original)} veces")
    target.write_text(text.replace(original, mutated), encoding="utf-8")
    return text


def main(selected):
    mutations = [m for m in MUTATIONS if not selected or m[0] in selected]
    suites = sorted({m[4] for m in mutations})
    summary = []

    with tempfile.TemporaryDirectory(prefix="mutate_") as tmp:
        project = Path(tmp)
        copy_project(project)

        for suite in suites:
            returncode, failed, output = run_suite(project, suite)
            if returncode != 0 or failed > 0:
                print(f"La suite {suite} no pasa sin mutaciones; se aborta.")
                print(output[-2000:])
                return 2
            print(f"Base {suite}: PASS")

        for ident, relpath, original, mutated, suite, description in mutations:
            backup = apply_mutation(project, relpath, original, mutated)
            try:
                returncode, failed, output = run_suite(project, suite)
            finally:
                (project / relpath).write_text(backup, encoding="utf-8")
            verdict = classify(returncode, failed, output)
            summary.append((ident, suite, verdict, description))
            print(f"{ident} [{suite}] {verdict}: {description}")

    print()
    print("Resumen de mutaciones")
    print("ID   Suite        Resultado   Descripcion")
    for ident, suite, verdict, description in summary:
        print(f"{ident}  {suite:<12} {verdict:<10}  {description}")
    survivors = [s for s in summary if s[2] != "DETECTADA"]
    print(f"Detectadas: {len(summary) - len(survivors)} de {len(summary)}")
    return 1 if survivors else 0


if __name__ == "__main__":
    sys.exit(main(set(sys.argv[1:])))
