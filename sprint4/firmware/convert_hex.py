#!/usr/bin/env python3
"""Convierte .hex de objcopy -O verilog (@ADDR + palabras apiladas) a $readmemh puro."""
import sys

def convert(input_file, output_file):
    words = []
    with open(input_file) as f:
        for line in f:
            line = line.strip()
            if not line or line.startswith('@'):
                continue
            words.extend(line.split())
    with open(output_file, 'w') as f:
        f.write('\n'.join(words) + '\n')
    print(f"Converted {len(words)} words -> {output_file}")

if __name__ == '__main__':
    convert(sys.argv[1], sys.argv[2])