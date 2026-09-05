#!/usr/bin/env python3
import sys
import re
import glob


def check_file(path):
    violations = []
    with open(path) as f:
        for lineno, line in enumerate(f, start=1):
            code_part = line.split('//')[0]
            masked = re.sub(r'for\s*\([^)]*\)', 'FORLOOP', code_part)
            semi_count = masked.count(';')
            if semi_count > 1:
                violations.append((lineno, line.rstrip()))
    return violations


def main():
    args = sys.argv[1:]
    if not args:
        print("Uso: check_line_style.py <archivo.sv> [archivo2.sv ...]")
        sys.exit(2)

    files = []
    for pattern in args:
        files.extend(glob.glob(pattern))

    total_violations = 0
    for f in files:
        for lineno, content in check_file(f):
            print(f"{f}:{lineno}: multiples sentencias en una linea -> {content}")
            total_violations += 1

    if total_violations > 0:
        print(f"ERROR: {total_violations} violacion(es) de 'una sentencia por linea' encontradas")
        sys.exit(1)

    print("OK: sin violaciones de multiples sentencias por linea")
    sys.exit(0)


if __name__ == "__main__":
    main()
