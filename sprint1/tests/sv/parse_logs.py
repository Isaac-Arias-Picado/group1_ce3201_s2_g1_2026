#!/usr/bin/env python3
import re
import sys
from datetime import datetime


def parse_log(log_file_path):
    try:
        with open(log_file_path, 'r') as f:
            content = f.read()
    except FileNotFoundError:
        print(f"Error: No se encontro el archivo {log_file_path}")
        return None

    compile_match = re.search(r"Errors:\s+(\d+),\s+Warnings:\s+(\d+)", content)
    compile_errors = int(compile_match.group(1)) if compile_match else 0
    compile_warnings = int(compile_match.group(2)) if compile_match else 0

    tb_match = re.search(r"Tests:\s+(\d+),\s+Errors:\s+(\d+)", content)
    tests_total = int(tb_match.group(1)) if tb_match else 0
    tests_failed = int(tb_match.group(2)) if tb_match else 0

    all_tests_passed_marker = "ALL_TESTS_PASSED" in content

    total_errors = compile_errors + tests_failed
    total_warnings = compile_warnings

    all_passed = (
        total_errors == 0
        and total_warnings == 0
        and tests_total > 0
        and all_tests_passed_marker
    )

    summary = {
        'timestamp': datetime.now().strftime("%Y-%m-%d %H:%M:%S"),
        'log_file': log_file_path,
        'compile_errors': compile_errors,
        'compile_warnings': compile_warnings,
        'tests_total': tests_total,
        'tests_failed': tests_failed,
        'total_errors': total_errors,
        'total_warnings': total_warnings,
        'all_tests_passed_marker': all_tests_passed_marker,
        'all_passed': all_passed
    }
    return summary


def write_summary(summary, output_file):
    with open(output_file, 'w') as f:
        f.write("==================================================\n")
        f.write("QUESTA TEST SUMMARY\n")
        f.write("==================================================\n")
        f.write(f"Fecha: {summary['timestamp']}\n")
        f.write(f"Archivo de log: {summary['log_file']}\n")
        f.write("--------------------------------------------------\n")
        f.write(f"Compilacion - Errores: {summary['compile_errors']}\n")
        f.write(f"Compilacion - Warnings: {summary['compile_warnings']}\n")
        f.write(f"Testbench - Tests totales: {summary['tests_total']}\n")
        f.write(f"Testbench - Tests fallidos: {summary['tests_failed']}\n")
        f.write(f"Marca ALL_TESTS_PASSED encontrada: {summary['all_tests_passed_marker']}\n")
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
