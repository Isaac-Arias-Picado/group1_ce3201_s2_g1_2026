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

    # --- Compilacion: extraer "Errors: N, Warnings: M" (aparece en vlog y vsim) ---
    qa_pattern = r"Errors:\s*(\d+),\s*Warnings:\s*(\d+)"
    qa_matches = re.findall(qa_pattern, content)

    # La primera aparicion suele ser del vlog (compilacion),
    # la segunda del vsim (simulacion).
    if len(qa_matches) >= 1:
        comp_errors = int(qa_matches[0][0])
        comp_warnings = int(qa_matches[0][1])
    else:
        comp_errors = 0
        comp_warnings = 0

    if len(qa_matches) >= 2:
        sim_errors = int(qa_matches[1][0])
        sim_warnings = int(qa_matches[1][1])
    else:
        sim_errors = 0
        sim_warnings = 0

    # --- Testbench: extraer "Tests: N, Errors: M" ---
    tb_pattern = r"Tests:\s*(\d+),\s*Errors:\s*(\d+)"
    tb_match = re.search(tb_pattern, content)

    if tb_match:
        tests_total = int(tb_match.group(1))
        tests_failed = int(tb_match.group(2))
    else:
        # Fallback: contar PASS/FAIL
        pass_pattern = r"PASS:"
        fail_pattern = r"FAIL BEHAVIORAL:|FAIL STRUCTURAL:|MISMATCH:"
        tests_passed = len(re.findall(pass_pattern, content))
        tests_failed = len(re.findall(fail_pattern, content))
        tests_total = tests_passed + tests_failed

    # --- Marca ALL_TESTS_PASSED ---
    all_tests_passed_marker = "ALL TESTS PASSED" in content

    # --- Totales agregados (compilacion + simulacion) para las claves ---
    total_errors = comp_errors + sim_errors
    total_warnings = comp_warnings + sim_warnings

    # PASSED solo si no hay errores de herramientas y no hay tests fallidos
    all_passed = (total_errors == 0 and tests_failed == 0 and tests_total > 0)

    summary = {
        'timestamp': datetime.now().strftime("%Y-%m-%d %H:%M:%S"),
        'log_file': log_file_path,
        'comp_errors': comp_errors,
        'comp_warnings': comp_warnings,
        'tests_total': tests_total,
        'tests_failed': tests_failed,
        'all_tests_passed_marker': all_tests_passed_marker,
        'total_errors': total_errors,
        'total_warnings': total_warnings,
        'all_passed': all_passed,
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
        f.write(f"Compilacion - Errores: {summary['comp_errors']}\n")
        f.write(f"Compilacion - Warnings: {summary['comp_warnings']}\n")
        f.write(f"Testbench - Tests totales: {summary['tests_total']}\n")
        f.write(f"Testbench - Tests fallidos: {summary['tests_failed']}\n")
        f.write(f"Marca ALL_TESTS_PASSED encontrada: {summary['all_tests_passed_marker']}\n")
        f.write("--------------------------------------------------\n")
        f.write(f"ERRORS={summary['total_errors']}\n")
        f.write(f"WARNINGS={summary['total_warnings']}\n")
        if summary['all_passed']:
            f.write("ALL_TESTS_PASSED\n")
        else:
            f.write("ALL_TESTS_FAILED\n")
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
    print(f"Total tests: {summary['tests_total']}, Fallidos: {summary['tests_failed']}")
    print(f"ERRORS={summary['total_errors']}")
    print(f"WARNINGS={summary['total_warnings']}")
    if summary['all_passed']:
        print("ALL_TESTS_PASSED")
    else:
        print("ALL_TESTS_FAILED")

    if summary['all_passed']:
        print("Estado: PASSED")
        sys.exit(0)
    else:
        print("Estado: FAILED")
        sys.exit(1)

if __name__ == "__main__":
    main()