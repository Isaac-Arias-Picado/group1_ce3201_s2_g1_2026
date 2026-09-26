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
    
    tests_total = 0
    tests_passed = 0
    tests_failed = 0
    errors = 0
    
    summary_pattern = r"Tests:\s+(\d+),\s+Errors:\s+(\d+)"
    match = re.search(summary_pattern, content)
    
    if match:
        tests_total = int(match.group(1))
        errors = int(match.group(2))
        tests_passed = tests_total - errors
        tests_failed = errors
    else:
        pass_pattern = r"PASS:"
        fail_pattern = r"FAIL BEHAVIORAL:|FAIL STRUCTURAL:|MISMATCH:"
        tests_passed = len(re.findall(pass_pattern, content))
        tests_failed = len(re.findall(fail_pattern, content))
        tests_total = tests_passed + tests_failed
    
    z_tests = len(re.findall(r"Z Test", content))
    x_tests = len(re.findall(r"X Test", content))
    
    # Extraer Errors y Warnings del log de Questa
    # Aparecen líneas como "Errors: 0, Warnings: 0" (dos veces: vlog y vsim)
    qa_pattern = r"Errors:\s*(\d+),\s*Warnings:\s*(\d+)"
    qa_matches = re.findall(qa_pattern, content)
    tool_errors = sum(int(e) for e, _ in qa_matches) if qa_matches else 0
    warnings = sum(int(w) for _, w in qa_matches) if qa_matches else 0
    
    summary = {
        'timestamp': datetime.now().strftime("%Y-%m-%d %H:%M:%S"),
        'log_file': log_file_path,
        'total_tests': tests_total,
        'tests_passed': tests_passed,
        'tests_failed': tests_failed,
        'tool_errors': tool_errors,
        'warnings': warnings,
        'z_tests': z_tests,
        'x_tests': x_tests,
        'all_passed': (tests_failed == 0 and tool_errors == 0 and tests_total > 0)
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
        f.write(f"Total de pruebas: {summary['total_tests']}\n")
        f.write(f"Pruebas pasadas:  {summary['tests_passed']}\n")
        f.write(f"Pruebas fallidas: {summary['tests_failed']}\n")
        f.write(f"Pruebas con Z:    {summary['z_tests']}\n")
        f.write(f"Pruebas con X:    {summary['x_tests']}\n")
        f.write("--------------------------------------------------\n")
        f.write(f"ERRORS={summary['tests_failed']}\n")
        f.write(f"WARNINGS={summary['warnings']}\n")
        f.write(f"Estado: {'PASSED' if summary['all_passed'] else 'FAILED'}\n")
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
    print(f"Total: {summary['total_tests']}, Pasadas: {summary['tests_passed']}, Fallidas: {summary['tests_failed']}")
    print(f"ERRORS={summary['tests_failed']}")
    print(f"WARNINGS={summary['warnings']}")
    
    if summary['all_passed']:
        print("Estado: PASSED")
        sys.exit(0)
    else:
        print("Estado: FAILED")
        sys.exit(1)

if __name__ == "__main__":
    main()