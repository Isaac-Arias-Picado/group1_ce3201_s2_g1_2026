#!/usr/bin/env python3
"""Resume el transcript de Questa en questa_test_summary.log.

Uso:
    python3 parse_logs.py transcript.log          # genera el resumen
    python3 parse_logs.py --verify [resumen.log]  # comprueba que el resumen
                                                  # corresponde a las fuentes actuales
"""
import hashlib
import re
import subprocess
import sys
from datetime import datetime
from pathlib import Path

EXPECTED_TESTBENCHES = 1
HERE = Path(__file__).resolve().parent

# Archivos que determinan el resultado de la simulación (relativos a tests/sv)
SOURCE_GLOBS = [
    "../../src/*.sv",
    "../../../sprint1/src/alu.sv",
    "../../../sprint1/src/alu_types_pkg.sv",
    "../../../sprint2/src/edge_detector.sv",
    "../../../sprint2/src/reset_bridge.sv",
    "../../../sprint2/src/sync_double_flop.sv",
    "../../../sprint3/blocks/vjtag_interface/vjtag_interface.sv",
    "../../../sprint3/src/regfile_32.sv",
    "../../../sprint3/src/control_regs.sv",
    "../../../sprint3/src/register_nb.sv",
    "../../../sprint3/src/vjtag_bus_bridge.sv",
    "../../firmware/firmware_pure.hex",
    "tb_system_top.sv",
    "run_questa.do",
]


def sources_sha256():
    files = []
    for pattern in SOURCE_GLOBS:
        files.extend(HERE.glob(pattern))
    digest = hashlib.sha256()
    for path in sorted(set(files), key=lambda p: p.resolve().as_posix()):
        rel = path.resolve().relative_to(HERE.parents[2]).as_posix()
        # Fin de línea normalizado: el hash no depende de core.autocrlf
        content = path.read_bytes().replace(b"\r\n", b"\n")
        digest.update(rel.encode() + b"\0" + content + b"\0")
    return digest.hexdigest()


def git_commit():
    try:
        out = subprocess.run(["git", "rev-parse", "--short", "HEAD"], cwd=HERE,
                             capture_output=True, text=True, check=True)
        return out.stdout.strip()
    except (OSError, subprocess.CalledProcessError):
        return "desconocido"


def parse_log(log_file_path):
    try:
        with open(log_file_path, 'rb') as f:
            raw = f.read()
    except FileNotFoundError:
        print(f"Error: No se encontro el archivo {log_file_path}")
        return None

    # PowerShell (Tee-Object / >) guarda en UTF-16 con BOM; Questa/UTF-8 en UTF-8
    if raw[:2] in (b'\xff\xfe', b'\xfe\xff'):
        content = raw.decode('utf-16', errors='replace')
    else:
        content = raw.decode('utf-8', errors='replace')

    compile_matches = re.findall(r"Errors:\s+(\d+),\s+Warnings:\s+(\d+)", content)
    compile_errors = sum(int(e) for e, _ in compile_matches)
    compile_warnings = sum(int(w) for _, w in compile_matches)

    tb_matches = re.findall(r"Tests:\s+(\d+),\s+Errors:\s+(\d+)", content)
    tests_total = sum(int(t) for t, _ in tb_matches)
    tests_failed = sum(int(e) for _, e in tb_matches)
    testbenches_run = len(tb_matches)

    passed_markers = content.count("ALL_TESTS_PASSED")

    version = re.search(r"((?:Questa|ModelSim)[^\r\n]*?(?:vlog|vsim)\s+\S+)", content)

    total_errors = compile_errors + tests_failed
    total_warnings = compile_warnings

    all_passed = (
        total_errors == 0
        and total_warnings == 0
        and tests_total > 0
        and testbenches_run == EXPECTED_TESTBENCHES
        and passed_markers == EXPECTED_TESTBENCHES
    )

    return {
        'timestamp': datetime.now().strftime("%Y-%m-%d %H:%M:%S"),
        'log_file': log_file_path,
        'simulator': version.group(1).strip() if version else "desconocido",
        'commit': git_commit(),
        'sources_sha256': sources_sha256(),
        'compile_errors': compile_errors,
        'compile_warnings': compile_warnings,
        'testbenches_run': testbenches_run,
        'tests_total': tests_total,
        'tests_failed': tests_failed,
        'passed_markers': passed_markers,
        'total_errors': total_errors,
        'total_warnings': total_warnings,
        'all_passed': all_passed
    }


def write_summary(summary, output_file):
    with open(output_file, 'w', newline='\n') as f:
        f.write("==================================================\n")
        f.write("QUESTA TEST SUMMARY\n")
        f.write("==================================================\n")
        f.write(f"Fecha: {summary['timestamp']}\n")
        f.write(f"Archivo de log: {summary['log_file']}\n")
        f.write(f"Simulador: {summary['simulator']}\n")
        f.write(f"Commit base: {summary['commit']}\n")
        f.write("--------------------------------------------------\n")
        f.write(f"Compilacion/simulacion - Errores: {summary['compile_errors']}\n")
        f.write(f"Compilacion/simulacion - Warnings: {summary['compile_warnings']}\n")
        f.write(f"Testbenches ejecutados: {summary['testbenches_run']}/{EXPECTED_TESTBENCHES}\n")
        f.write(f"Tests totales: {summary['tests_total']}\n")
        f.write(f"Tests fallidos: {summary['tests_failed']}\n")
        f.write(f"Marcas ALL_TESTS_PASSED: {summary['passed_markers']}/{EXPECTED_TESTBENCHES}\n")
        f.write("--------------------------------------------------\n")
        f.write(f"SOURCES_SHA256={summary['sources_sha256']}\n")
        f.write(f"ERRORS={summary['total_errors']}\n")
        f.write(f"WARNINGS={summary['total_warnings']}\n")
        if summary['all_passed']:
            f.write("ALL_TESTS_PASSED\n")
        else:
            f.write("TESTS_FAILED\n")
        f.write("==================================================\n")


def verify(summary_file):
    try:
        text = Path(summary_file).read_text(errors='replace')
    except FileNotFoundError:
        print(f"Error: No se encontro el archivo {summary_file}")
        return 1
    match = re.search(r"^SOURCES_SHA256=([0-9a-f]{64})\s*$", text, re.MULTILINE)
    if match is None:
        print("Error: el resumen no tiene SOURCES_SHA256; regenerarlo con make simulate_questa")
        return 1
    current = sources_sha256()
    if match.group(1) != current:
        print("Error: el resumen de Questa no corresponde a las fuentes actuales.")
        print(f"  resumen: {match.group(1)}")
        print(f"  actual:  {current}")
        print("Regenerarlo con make simulate_questa y versionar questa_test_summary.log.")
        return 1
    print("Resumen de Questa consistente con las fuentes actuales.")
    return 0


def main():
    if len(sys.argv) > 1 and sys.argv[1] == "--verify":
        summary_file = sys.argv[2] if len(sys.argv) > 2 else str(HERE / "questa_test_summary.log")
        sys.exit(verify(summary_file))

    input_file = "transcript.log"
    output_file = "questa_test_summary.log"

    if len(sys.argv) > 1:
        input_file = sys.argv[1]

    print(f"Procesando archivo: {input_file}")
    summary = parse_log(input_file)

    if summary is None:
        print("Error: No se pudo procesar el archivo de log")
        sys.exit(1)

    write_summary(summary, output_file)
    print(f"Resumen escrito en: {output_file}")
    print(f"ERRORS={summary['total_errors']}, WARNINGS={summary['total_warnings']}")

    if summary['all_passed']:
        print("Estado: PASSED")
        sys.exit(0)
    else:
        print("Estado: FAILED")
        sys.exit(1)


if __name__ == "__main__":
    main()
