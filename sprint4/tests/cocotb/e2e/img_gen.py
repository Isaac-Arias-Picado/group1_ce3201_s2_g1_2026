#!/usr/bin/env python3
"""
Genera la imagen de prueba (64 píxeles) + ground truth para el test E2E.
- img_reduced.hex: 64 palabras de 32 bits (1 píxel por palabra, 0..255)
- img_expected.json: píxeles originales, histograma esperado, binarización esperada
"""
import json
import numpy as np
from pathlib import Path

NUM_PIXELS = 64
THRESHOLD  = 128
SEED       = 42

def main():
    out_dir = Path(__file__).parent
    rng = np.random.default_rng(SEED)
    pixels = rng.integers(0, 256, size=NUM_PIXELS, dtype=np.uint8)

    # .hex en formato $readmemh (1 palabra de 8 hex chars por línea)
    hex_path = out_dir / "img_reduced.hex"
    with open(hex_path, "w") as f:
        for p in pixels:
            f.write(f"{int(p):08x}\n")
    print(f"✓ {hex_path} ({NUM_PIXELS} palabras)")

    # Ground truth
    hist = np.bincount(pixels, minlength=256).tolist()
    binarized = (pixels >= THRESHOLD).astype(np.uint8) * 255

    json_path = out_dir / "img_expected.json"
    with open(json_path, "w") as f:
        json.dump({
            "num_pixels":  NUM_PIXELS,
            "threshold":   THRESHOLD,
            "pixels":      [int(p) for p in pixels],
            "histogram":   hist,
            "binarized":   binarized.tolist(),
        }, f, indent=2)
    print(f"✓ {json_path}")
    print(f"  sum(hist) = {sum(hist)} (debe ser {NUM_PIXELS})")
    print(f"  pixels >= {THRESHOLD}: {(pixels >= THRESHOLD).sum()}")

if __name__ == "__main__":
    main()