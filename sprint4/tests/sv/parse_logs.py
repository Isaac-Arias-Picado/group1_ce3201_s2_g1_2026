#!/usr/bin/env python3
import re
import sys
from datetime import datetime

EXPECTED_TESTBENCHES = 6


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
    with open(output_file, 'w') as f:
        f.write("==================================================\n")
        f.write("QUESTA TEST SUMMARY\n")
        f.write("==================================================\n")
        f.write(f"Fecha: {summary['timestamp']}\n")
        f.write(f"Archivo de log: {summary['log_file']}\n")
        f.write("--------------------------------------------------\n")
        f.write(f"Compilacion/simulacion - Errores: {summary['compile_errors']}\n")
        f.write(f"Compilacion/simulacion - Warnings: {summary['compile_warnings']}\n")
        f.write(f"Testbenches ejecutados: {summary['testbenches_run']}/{EXPECTED_TESTBENCHES}\n")
        f.write(f"Tests totales: {summary['tests_total']}\n")
        f.write(f"Tests fallidos: {summary['tests_failed']}\n")
        f.write(f"Marcas ALL_TESTS_PASSED: {summary['passed_markers']}/{EXPECTED_TESTBENCHES}\n")
        f.write("--------------------------------------------------\n")
        f.write(f"ERRORS={summary['total_errors']}\n")
        f.write(f"WARNINGS={summary['total_warnings']}\n")
        if summary['all_passed']:
            f.write("ALL_TESTS_PASSED\n")
        else:
            f.write("TESTS_FAILED\n")
        f.write("==================================================\n")


def main():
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