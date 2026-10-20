import argparse
import logging
import time
from pathlib import Path

import numpy as np
from PIL import Image

import jtag_fpga

IMAGE_WIDTH = 128
IMAGE_HEIGHT = 128
PIXEL_COUNT = IMAGE_WIDTH * IMAGE_HEIGHT

# Direcciones MMIO 
REG_X1_INPUT   = 0x20004
REG_X2_OUTPUT  = 0x20008
REG_THRESHOLD  = 0x4000C
REG_TIMER_LIM  = 0x40008
REG_CTRL       = 0x40000
REG_STATUS     = 0x40004
RAM_INPUT      = 0x00000
RAM_OUTPUT     = 0x10000

TRANSFER_TIMEOUT = 30.0
POLL_INTERVAL = 0.1

def load_grayscale_image(image_path):
    with Image.open(image_path) as source:
        return source.convert("L").resize(
            (IMAGE_WIDTH, IMAGE_HEIGHT), Image.Resampling.LANCZOS
        )

def send_image(connection, image, threshold):
    # 1. Configurar punteros base y threshold
    print("Configurando registros...")
    jtag_fpga.write_value_to_fpga(connection, REG_X1_INPUT, RAM_INPUT)
    jtag_fpga.write_value_to_fpga(connection, REG_X2_OUTPUT, RAM_OUTPUT)
    jtag_fpga.write_value_to_fpga(connection, REG_THRESHOLD, threshold)
    jtag_fpga.write_value_to_fpga(connection, REG_TIMER_LIM, 500000)

    # 2. Enviar píxeles a la RAM (1 píxel por palabra de 32 bits)
    pixels = np.asarray(image).reshape(-1).tolist()
    upload_started = time.perf_counter()
    
    for i, pixel in enumerate(pixels):
        addr = RAM_INPUT + (i * 4)
        jtag_fpga.write_value_to_fpga(connection, addr, pixel)
        if (i + 1) % 1024 == 0:
            elapsed = time.perf_counter() - upload_started
            print(f"\rUploaded {i+1}/{PIXEL_COUNT} pixels in {elapsed:.1f}s", end="", flush=True)
    print()
    
    # 3. Dar Start
    print("Iniciando procesamiento en FPGA...")
    jtag_fpga.write_value_to_fpga(connection, REG_CTRL, 1)

def read_image(connection, timeout, threshold):
    deadline = time.monotonic() + timeout
    print("Esperando done...")
    while time.monotonic() < deadline:
        status = jtag_fpga.read_value_from_fpga(connection, REG_STATUS)
        
        if status & 0x4: # Bit 2: timeout
            raise RuntimeError("FPGA experimentó un timeout.")
        if status & 0x2: # Bit 1: done
            print("¡Procesamiento terminado!")
            break
        time.sleep(POLL_INTERVAL)
    else:
        raise TimeoutError("Timed out waiting for FPGA processing.")

    # 4. Leer resultados
    print("Leyendo imagen de salida...")
    output_pixels = []
    for i in range(PIXEL_COUNT):
        addr = RAM_OUTPUT + (i * 4)
        word = jtag_fpga.read_value_from_fpga(connection, addr)
        output_pixels.append(word & 0xFF) # Extraer los 8 bits del píxel
        if (i + 1) % 1024 == 0:
            print(f"\rRead {i+1}/{PIXEL_COUNT} pixels", end="", flush=True)
    print()
    return output_pixels

def display_images(source_image, output_pixels):
    import matplotlib.pyplot as plt
    output_image = Image.new("L", (IMAGE_WIDTH, IMAGE_HEIGHT))
    output_image.putdata(output_pixels)

    figure, axes = plt.subplots(1, 2, figsize=(10, 5))
    axes[0].imshow(np.asarray(source_image), cmap="gray", vmin=0, vmax=255)
    axes[0].set_title("Entrada (Original)")
    axes[1].imshow(np.asarray(output_image), cmap="gray", vmin=0, vmax=255)
    axes[1].set_title("Salida (Binarizada)")
    for ax in axes:
        ax.set_xticks([])
        ax.set_yticks([])
    plt.show()

def main(argv=None):
    parser = argparse.ArgumentParser(description="Test End-to-End Sprint 3.")
    parser.add_argument("image", type=Path, help="Ruta de la imagen de entrada")
    parser.add_argument("--threshold", type=int, default=128, help="Umbral (0-255)")
    parser.add_argument("--host", default=jtag_fpga.HOST)
    parser.add_argument("--port", type=int, default=jtag_fpga.PORT)
    args = parser.parse_args(argv)

    # Validar que el ancho de datos sea 32 
    if jtag_fpga.DATA_WIDTH != 32:
        parser.error("Este diseño requiere un ancho de datos JTAG de 32 bits.")

    try:
        image = load_grayscale_image(args.image)
    except Exception as exc:
        parser.error(f"No se pudo cargar la imagen {args.image}: {exc}")

    connection = jtag_fpga.open_connection(args.host, args.port)
    if connection is None:
        return 1

    try:
        send_image(connection, image, args.threshold)
        output_pixels = read_image(connection, TRANSFER_TIMEOUT, args.threshold)
        
        # Verificación de la binarización
        expected_pixels = [255 if p >= args.threshold else 0 for p in np.asarray(image).reshape(-1)]
        if output_pixels != expected_pixels:
            print("ADVERTENCIA: La salida de la FPGA no coincide exactamente con lo esperado.")
        else:
            print("ÉXITO: La imagen binarizada coincide perfectamente.")

        display_images(image, output_pixels)
    except Exception as exc:
        logging.error("Fallo en la transferencia: %s", exc)
        return 1
    finally:
        connection.close()
    return 0

if __name__ == "__main__":
    logging.basicConfig(level=logging.INFO, format="|%(levelname)s| %(message)s")
    raise SystemExit(main())