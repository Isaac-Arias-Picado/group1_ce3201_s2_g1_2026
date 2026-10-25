import argparse
import logging
import time
from pathlib import Path

import numpy as np
from PIL import Image

import jtag_fpga

# --- CONFIGURACIÓN DE TU SPRINT 3 ---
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
REG_X5_COUNTER = 0x20014  # Registro x5 (contador de píxeles procesados)
RAM_INPUT      = 0x00000
RAM_OUTPUT     = 0x10000

JTAG_DELAY = 0.01 

def load_grayscale_image(image_path):
    with Image.open(image_path) as source:
        return source.convert("L").resize(
            (IMAGE_WIDTH, IMAGE_HEIGHT), Image.Resampling.LANCZOS
        )

def send_image(connection, image, threshold, timer_limit):
    print(f"Configurando registros (TH={threshold}, TIMER={timer_limit})...")
    jtag_fpga.write_value_to_fpga(connection, REG_X1_INPUT, RAM_INPUT)
    time.sleep(JTAG_DELAY)
    jtag_fpga.write_value_to_fpga(connection, REG_X2_OUTPUT, RAM_OUTPUT)
    time.sleep(JTAG_DELAY)
    jtag_fpga.write_value_to_fpga(connection, REG_THRESHOLD, threshold)
    time.sleep(JTAG_DELAY)
    jtag_fpga.write_value_to_fpga(connection, REG_TIMER_LIM, timer_limit)
    time.sleep(JTAG_DELAY)

    pixels = np.asarray(image).reshape(-1).tolist()
    upload_started = time.perf_counter()
    
    print("Subiendo imagen...")
    for i, pixel in enumerate(pixels):
        addr = RAM_INPUT + (i * 4)
        jtag_fpga.write_value_to_fpga(connection, addr, pixel)
        time.sleep(JTAG_DELAY)
        
        if (i + 1) % 2048 == 0:
            elapsed = time.perf_counter() - upload_started
            print(f"\rUploaded {i+1}/{PIXEL_COUNT} pixels in {elapsed:.1f}s", end="", flush=True)
    print()
    
    print("Iniciando procesamiento en FPGA...")
    jtag_fpga.write_value_to_fpga(connection, REG_CTRL, 1)
    time.sleep(JTAG_DELAY)

def read_image(connection):
    print("Esperando done o timeout...")
    
    # Polling de STATUS
    while True:
        status = jtag_fpga.read_value_from_fpga(connection, REG_STATUS)
        time.sleep(0.1)
        if status & 0x2: # done
            print("¡Procesamiento terminado exitosamente (done=1)!")
            processed_pixels = PIXEL_COUNT
            break
        if status & 0x4: # timeout
            print("¡TIMEOUT detectado en la FPGA!")
            processed_pixels = jtag_fpga.read_value_from_fpga(connection, REG_X5_COUNTER)
            print(f"Píxeles procesados antes del corte: {processed_pixels} / {PIXEL_COUNT}")
            break

    print("Leyendo imagen de salida...")
    output_pixels = []
    for i in range(PIXEL_COUNT):
        if i < processed_pixels:
            word = jtag_fpga.read_value_from_fpga(connection, RAM_OUTPUT + (i * 4))
            output_pixels.append(word & 0xFF)
        else:
            # RELLENO CON BLANCO
            output_pixels.append(255)
            
        time.sleep(JTAG_DELAY)
        if (i + 1) % 2048 == 0:
            print(f"\rRead {i+1}/{PIXEL_COUNT} pixels", end="", flush=True)
    print()
    return output_pixels, processed_pixels

def verify_image(source_image, output_pixels, processed_pixels, threshold):
    """Compara la imagen de salida de la FPGA con la esperada en Python."""
    if processed_pixels < PIXEL_COUNT:
        print("\n--- VERIFICACIÓN ---")
        print(f"La FPGA se cortó por timeout a los {processed_pixels} píxeles.")
        print("El resto de la imagen fue rellenado con blanco (255) por el host.")
        return  # No validamos la imagen completa porque no se procesó toda

    print("\n--- VERIFICACIÓN DE IMAGEN COMPLETA ---")
    # Calcular cómo debería ser la imagen
    pixels_in = np.asarray(source_image).reshape(-1)
    expected_pixels = [255 if p >= threshold else 0 for p in pixels_in]
    
    # Comparar con lo que devolvió la FPGA
    errores = 0
    for i in range(PIXEL_COUNT):
        if output_pixels[i] != expected_pixels[i]:
            if errores < 5: # Mostrar solo los primeros 5 errores
                print(f"  Error en pixel {i}: esperado {expected_pixels[i]}, obtenido {output_pixels[i]}")
            errores += 1
            
    if errores == 0:
        print("EXITO: La imagen binarizada coincide perfectamente con la esperada en Python.")
    else:
        print(f"FALLO: Hubo {errores} píxeles que no coinciden con el resultado esperado.")

def display_images(source_image, output_pixels, processed_pixels):
    import matplotlib.pyplot as plt
    output_image = Image.new("L", (IMAGE_WIDTH, IMAGE_HEIGHT))
    output_image.putdata(output_pixels)

    figure, axes = plt.subplots(1, 2, figsize=(10, 5))
    axes[0].imshow(np.asarray(source_image), cmap="gray", vmin=0, vmax=255)
    axes[0].set_title("Entrada (Original)")
    
    axes[1].imshow(np.asarray(output_image), cmap="gray", vmin=0, vmax=255)
    if processed_pixels < PIXEL_COUNT:
        axes[1].set_title(f"Salida (Timeout a los {processed_pixels} px)")
    else:
        axes[1].set_title("Salida (Binarizada)")
        
    for ax in axes:
        ax.set_xticks([])
        axes[0].set_yticks([])
    plt.show()

def main(argv=None):
    parser = argparse.ArgumentParser(description="Test End-to-End Sprint 3.")
    parser.add_argument("image", type=Path, help="Ruta de la imagen de entrada")
    parser.add_argument("--threshold", type=int, default=128, help="Umbral (0-255)")
    parser.add_argument("--timer-limit", type=int, default=500000, help="Límite del timer en la FPGA (ciclos)")
    parser.add_argument("--host", default="localhost")
    parser.add_argument("--port", type=int, default=2540)
    args = parser.parse_args(argv)

    try:
        image = load_grayscale_image(args.image)
    except Exception as exc:
        parser.error(f"No se pudo cargar la imagen {args.image}: {exc}")

    connection = jtag_fpga.open_connection(args.host, args.port)
    if connection is None:
        return 1

    try:
        send_image(connection, image, args.threshold, args.timer_limit)
        output_pixels, processed_pixels = read_image(connection)
        
        verify_image(image, output_pixels, processed_pixels, args.threshold)
        display_images(image, output_pixels, processed_pixels)
    except Exception as exc:
        logging.error("Fallo en la transferencia: %s", exc)
        return 1
    finally:
        connection.close()
    return 0

if __name__ == "__main__":
    # CAMBIO ACÁ: Solo mostrar WARNINGs para limpiar la consola
    logging.basicConfig(level=logging.WARNING, format="|%(levelname)s| %(message)s")
    raise SystemExit(main())