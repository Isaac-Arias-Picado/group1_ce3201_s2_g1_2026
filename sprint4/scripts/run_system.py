import argparse
import logging
import sys
import time
from pathlib import Path

import numpy as np
from PIL import Image

# El cliente JTAG y su servidor TCL se reutilizan desde el Sprint 3
sys.path.append(str(Path(__file__).resolve().parents[2] / "sprint3" / "scripts"))

import jtag_fpga

IMAGE_WIDTH = IMAGE_HEIGHT = 128
PIXEL_COUNT = IMAGE_WIDTH * IMAGE_HEIGHT
HIST_BINS = 256
IMEM_WORDS = 2048

IMEM_BASE    = 0x00000
IMG_IN_BASE  = 0x10000
IMG_OUT_BASE = 0x20000
HIST_BASE    = 0x30000
REG_LEDR     = 0x40000
REG_CTRL     = 0x50000
REG_STATUS   = 0x50004
REG_TH       = 0x5000C
REG_IMG_SIZE = 0x50010
BRIDGE_STATUS = 0xFFFFFFF0

ST_BUSY, ST_DONE = 0x1, 0x2
CTRL_START, CTRL_SOFT_RESET = 0x1, 0x2

DEFAULT_FIRMWARE = Path(__file__).resolve().parent.parent / "firmware" / "firmware_pure.hex"


def load_firmware(path):
    """Lee firmware_pure.hex: una palabra hex de 32 bits por línea, contigua desde 0."""
    words = []
    for n, line in enumerate(path.read_text().splitlines(), start=1):
        line = line.strip()
        if not line:
            continue
        if line.startswith("@"):
            raise ValueError(f"{path}:{n}: tiene direcciones '@'; use firmware_pure.hex")
        value = int(line, 16)
        if value > 0xFFFF_FFFF:
            raise ValueError(f"{path}:{n}: '{line}' no cabe en 32 bits")
        words.append(value)
    if not words:
        raise ValueError(f"{path} está vacío")
    if len(words) > IMEM_WORDS:
        raise ValueError(f"{len(words)} instrucciones: no caben en la RAM (máx. {IMEM_WORDS})")
    return words

def write_block(conn, base, words, delay, label):
    t0 = time.perf_counter()
    for i, word in enumerate(words):
        jtag_fpga.write_value_to_fpga(conn, base + 4 * i, int(word))
        if delay:
            time.sleep(delay)
        if (i + 1) % 2048 == 0 or i + 1 == len(words):
            print(f"\r  {label}: {i + 1}/{len(words)} ({time.perf_counter() - t0:.1f} s)",
                  end="", flush=True)
    print()


def read_word(conn, addr):
    value = jtag_fpga.read_value_from_fpga(conn, addr)
    if value is None:
        raise IOError(f"lectura fallida en 0x{addr:05X}")
    return value


def read_block(conn, base, count, label):
    out = []
    for i in range(count):
        out.append(read_word(conn, base + 4 * i))
        if (i + 1) % 2048 == 0 or i + 1 == count:
            print(f"\r  {label}: {i + 1}/{count}", end="", flush=True)
    print()
    return out


def verify_samples(conn, base, words, label):
    """Lee de vuelta la primera, la del medio y la última palabra escrita."""
    for i in sorted({0, len(words) // 2, len(words) - 1}):
        got = read_word(conn, base + 4 * i)
        if got != words[i]:
            raise RuntimeError(f"{label}[{i}]: escrito 0x{words[i]:08X}, leído 0x{got:08X}")
    print(f"  {label}: verificación de muestra OK")

def ensure_idle(conn):
    """La imem solo se puede escribir con el CPU inactivo."""
    status = read_word(conn, REG_STATUS)
    if status & ST_BUSY:
        print("  CPU ocupado: enviando soft reset")
        jtag_fpga.write_value_to_fpga(conn, REG_CTRL, CTRL_SOFT_RESET)
        if read_word(conn, REG_STATUS) & ST_BUSY:
            raise RuntimeError("el CPU sigue ocupado tras el soft reset; no se puede cargar firmware")


def configure_and_start(conn, size, threshold):
    jtag_fpga.write_value_to_fpga(conn, REG_IMG_SIZE, size)
    jtag_fpga.write_value_to_fpga(conn, REG_TH, threshold)
    for addr, want in ((REG_IMG_SIZE, size), (REG_TH, threshold)):
        got = read_word(conn, addr)
        if got != want:
            raise RuntimeError(f"registro 0x{addr:05X}: escrito {want}, leído {got}")
    jtag_fpga.write_value_to_fpga(conn, REG_CTRL, CTRL_START)

def wait_finish(conn, poll_interval, max_wait):
    """Devuelve 'done' o 'hang' (el CPU no terminó en max_wait segundos)."""
    t0 = time.monotonic()
    while time.monotonic() - t0 < max_wait:
        status = read_word(conn, REG_STATUS)
        if status & ST_DONE:
            return "done", time.monotonic() - t0
        time.sleep(poll_interval)
    return "hang", max_wait

def validate(pixels, threshold, hist, out):
    """Compara contra el resultado exacto calculado con NumPy.
    Con hist = None solo se valida la imagen de salida."""
    px = np.asarray(pixels)
    exp_out = np.where(px >= threshold, 255, 0)
    got_out = np.asarray(out) & 0xFF

    ok = True
    if hist is not None:
        exp_hist = np.bincount(px, minlength=HIST_BINS)
        got_hist = np.asarray(hist)
        if got_hist.sum() != PIXEL_COUNT:
            print(f"  FAIL: suma del histograma = {got_hist.sum()}, esperado {PIXEL_COUNT}")
            ok = False
        bad_bins = np.flatnonzero(got_hist != exp_hist)
        if bad_bins.size:
            k = bad_bins[0]
            print(f"  FAIL: {bad_bins.size} contadores distintos (ej. bin {k}: {got_hist[k]} vs {exp_hist[k]})")
            ok = False
    bad_px = np.flatnonzero(got_out != exp_out)
    if bad_px.size:
        i = bad_px[0]
        print(f"  FAIL: {bad_px.size} píxeles distintos (ej. píxel {i}: {got_out[i]} vs {exp_out[i]})")
        ok = False
    if ok:
        checked = "imagen de salida exacta" if hist is None else "histograma e imagen de salida exactos"
        print(f"  PASS: {checked}")
    return ok

def display(pixels, out, hist, threshold, save_path, show):
    import matplotlib
    if not show:
        matplotlib.use("Agg")       # sin ventana: solo guardar el PNG
    import matplotlib.pyplot as plt

    panels = 2 if hist is None else 3
    fig, axes = plt.subplots(1, panels, figsize=(5 * panels, 5))
    ax0, ax1 = axes[0], axes[1]
    ax0.imshow(np.reshape(pixels, (IMAGE_HEIGHT, IMAGE_WIDTH)), cmap="gray", vmin=0, vmax=255)
    ax0.set_title("Entrada (original)")
    ax1.imshow(np.reshape(np.asarray(out) & 0xFF, (IMAGE_HEIGHT, IMAGE_WIDTH)),
               cmap="gray", vmin=0, vmax=255)
    ax1.set_title(f"Salida binarizada (TH={threshold})")
    for ax in (ax0, ax1):
        ax.set_xticks([])
        ax.set_yticks([])

    if hist is not None:
        ax2 = axes[2]
        ax2.bar(range(HIST_BINS), hist, width=1.0)
        ax2.axvline(threshold, color="red", linestyle="--", label=f"umbral = {threshold}")
        ax2.set_xlim(0, HIST_BINS - 1)
        ax2.set_xlabel("Intensidad")
        ax2.set_ylabel("Frecuencia")
        ax2.set_title("Histograma (calculado por el RV32I)")
        ax2.legend()

    fig.tight_layout()
    if save_path:
        fig.savefig(save_path, dpi=120)
        print(f"  gráfica guardada en {save_path}")
    if show:
        plt.show()

def main(argv=None):
    p = argparse.ArgumentParser(description="Host proyecto final: firmware + imagen vía vJTAG")
    p.add_argument("image", type=Path)
    p.add_argument("--firmware", type=Path, default=DEFAULT_FIRMWARE)
    p.add_argument("--threshold", type=int, default=128)
    p.add_argument("--sin-histograma", action="store_true",
                   help="el firmware no calcula histograma: solo validar la imagen de salida")
    p.add_argument("--delay", type=float, default=0.0, help="pausa entre escrituras (s)")
    p.add_argument("--max-wait", type=float, default=30.0, help="espera máxima del script (s)")
    p.add_argument("--poll", type=float, default=0.1)
    p.add_argument("--host", default="localhost")
    p.add_argument("--port", type=int, default=2540)
    p.add_argument("--save", type=Path, help="guardar la gráfica en un PNG")
    p.add_argument("--no-show", action="store_true", help="no abrir la ventana")
    args = p.parse_args(argv)

    if not 0 <= args.threshold <= 255:
        p.error("--threshold debe estar entre 0 y 255")

    try:
        firmware = load_firmware(args.firmware)
    except (OSError, ValueError) as exc:
        p.error(str(exc))
    with Image.open(args.image) as src:
        img = src.convert("L").resize((IMAGE_WIDTH, IMAGE_HEIGHT), Image.Resampling.LANCZOS)
    pixels = np.asarray(img).reshape(-1).tolist()

    conn = jtag_fpga.open_connection(args.host, args.port)
    if conn is None:
        return 1
    try:
        print("[1/6] Verificando que el CPU esté inactivo")
        ensure_idle(conn)
        print(f"[2/6] Cargando firmware ({len(firmware)} instrucciones)")
        write_block(conn, IMEM_BASE, firmware, args.delay, "firmware")
        verify_samples(conn, IMEM_BASE, firmware, "firmware")
        print("[3/6] Cargando imagen")
        write_block(conn, IMG_IN_BASE, pixels, args.delay, "imagen")
        verify_samples(conn, IMG_IN_BASE, pixels, "imagen")
        if read_word(conn, BRIDGE_STATUS) & 0x4:
            print("  AVISO: el puente reporta overrun; se perdieron comandos (--delay)")

        print("[4/6] Configurando y arrancando")
        configure_and_start(conn, PIXEL_COUNT, args.threshold)
        result, elapsed = wait_finish(conn, args.poll, args.max_wait)
        print(f"  resultado: {result} ({elapsed:.2f} s)")
        if result == "hang":
            print("  El CPU no terminó: revise el firmware y el bit busy con SignalTap")
            return 1

        print("[5/6] Descargando resultados")
        hist = None if args.sin_histograma else read_block(conn, HIST_BASE, HIST_BINS, "histograma")
        out = read_block(conn, IMG_OUT_BASE, PIXEL_COUNT, "salida")

        print("[6/6] Validando")
        ok = validate(pixels, args.threshold, hist, out)
        jtag_fpga.write_value_to_fpga(conn, REG_LEDR, 0x3FF if ok else 0x201)
        display(pixels, out, hist, args.threshold, args.save, not args.no_show)
        return 0 if ok else 1
    finally:
        conn.close()


if __name__ == "__main__":
    logging.basicConfig(level=logging.WARNING, format="|%(levelname)s| %(message)s")
    sys.exit(main())