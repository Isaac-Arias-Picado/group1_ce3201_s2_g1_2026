import time
from pathlib import Path
import numpy as np
from PIL import Image
import jtag_fpga
import logging

# --- CONFIGURACIÓN DE TU SPRINT 3 ---
IMAGE_WIDTH = 128
IMAGE_HEIGHT = 128
PIXEL_COUNT = IMAGE_WIDTH * IMAGE_HEIGHT

REG_X1_INPUT   = 0x20004
REG_X2_OUTPUT  = 0x20008
REG_THRESHOLD  = 0x4000C
REG_TIMER_LIM  = 0x40008
REG_CTRL       = 0x40000
REG_STATUS     = 0x40004
REG_X5_COUNTER = 0x20014
RAM_INPUT      = 0x00000
RAM_OUTPUT     = 0x10000

JTAG_DELAY = 0.01 

# --- FUNCIÓN PARA CONVERTIR DECIMAL A BCD ---
def decimal_a_bcd(val):
    """Convierte un numero decimal a BCD para los displays HEX."""
    bcd = 0
    shift = 0
    for _ in range(6):  # Máximo 6 dígitos
        bcd |= (val % 10) << shift
        val //= 10
        shift += 4
    return bcd

def bcd_a_decimal(val):
    """Convierte un valor BCD a decimal para mostrar por consola."""
    dec = 0
    mult = 1
    for _ in range(6):
        dec += (val & 0xF) * mult
        mult *= 10
        val >>= 4
    return dec

# --- FUNCIONES DE IMAGEN ---
def load_grayscale_image(image_path):
    with Image.open(image_path) as source:
        return source.convert("L").resize(
            (IMAGE_WIDTH, IMAGE_HEIGHT), Image.Resampling.LANCZOS
        )

def run_image_flow(conn, image_path, threshold, timer_limit):
    try:
        image = load_grayscale_image(image_path)
    except Exception as exc:
        print(f"Error al cargar imagen: {exc}")
        return

    print(f"Configurando (TH={threshold}, TIMER={timer_limit})...")
    jtag_fpga.write_value_to_fpga(conn, REG_X1_INPUT, RAM_INPUT)
    time.sleep(JTAG_DELAY)
    jtag_fpga.write_value_to_fpga(conn, REG_X2_OUTPUT, RAM_OUTPUT)
    time.sleep(JTAG_DELAY)
    jtag_fpga.write_value_to_fpga(conn, REG_THRESHOLD, threshold)
    time.sleep(JTAG_DELAY)
    jtag_fpga.write_value_to_fpga(conn, REG_TIMER_LIM, timer_limit)
    time.sleep(JTAG_DELAY)

    pixels = np.asarray(image).reshape(-1).tolist()
    print("Subiendo imagen...")
    
    for i, pixel in enumerate(pixels):
        jtag_fpga.write_value_to_fpga(conn, RAM_INPUT + (i * 4), pixel)
        time.sleep(JTAG_DELAY)
        if (i + 1) % 2048 == 0:
            print(f"\rUploaded {i+1}/{PIXEL_COUNT}", end="", flush=True)
    print()

    print("Iniciando procesamiento...")
    jtag_fpga.write_value_to_fpga(conn, REG_CTRL, 1)
    time.sleep(JTAG_DELAY)

    print("Esperando done/timeout...")
    while True:
        status = jtag_fpga.read_value_from_fpga(conn, REG_STATUS)
        time.sleep(0.1)
        if status & 0x2:
            print("¡Done=1!")
            processed_pixels = PIXEL_COUNT
            break
        if status & 0x4:
            print("¡TIMEOUT detectado!")
            processed_pixels = jtag_fpga.read_value_from_fpga(conn, REG_X5_COUNTER)
            print(f"Cortado a los {processed_pixels} px.")
            break

    print("Leyendo salida...")
    output_pixels = []
    for i in range(PIXEL_COUNT):
        if i < processed_pixels:
            word = jtag_fpga.read_value_from_fpga(conn, RAM_OUTPUT + (i * 4))
            output_pixels.append(word & 0xFF)
        else:
            output_pixels.append(255)
        time.sleep(JTAG_DELAY)
        if (i + 1) % 2048 == 0:
            print(f"\rRead {i+1}/{PIXEL_COUNT}", end="", flush=True)
    print()

    # Verificación
    print("\n--- VERIFICACIÓN ---")
    if processed_pixels == PIXEL_COUNT:
        pixels_in = np.asarray(image).reshape(-1)
        expected_pixels = [255 if p >= threshold else 0 for p in pixels_in]
        errores = sum(1 for i in range(PIXEL_COUNT) if output_pixels[i] != expected_pixels[i])
        
        if errores == 0:
            print("EXITO: La imagen coincide perfectamente con la esperada.")
        else:
            print(f"FALLO: {errores} píxeles no coinciden.")
    else:
        print("La imagen se cortó por timeout y se rellenó con blanco.")

    # Mostrar con Matplotlib
    import matplotlib.pyplot as plt
    output_image = Image.new("L", (IMAGE_WIDTH, IMAGE_HEIGHT))
    output_image.putdata(output_pixels)
    figure, axes = plt.subplots(1, 2, figsize=(10, 5))
    axes[0].imshow(np.asarray(image), cmap="gray", vmin=0, vmax=255)
    axes[0].set_title("Entrada")
    axes[1].imshow(np.asarray(output_image), cmap="gray", vmin=0, vmax=255)
    axes[1].set_title("Salida")
    plt.show()


# --- CONSOLA INTERACTIVA ---
def main():
    print("Conectando al servidor TCL (localhost:2540)...")
    conn = jtag_fpga.open_connection("localhost", 2540)
    if conn is None:
        print("No se pudo conectar. Asegúrate de que el servidor TCL esté corriendo.")
        return

    print("\n=== CONSOLA SPRINT 3 ===")
    print("Comandos disponibles:")
    print("  write <addr> <valor>      (ej. write 0x30000 255)")
    print("  read <addr> [esperado]    (ej. read 0x40004 o read 0x30004 1234)")
    print("  image <ruta> <th> <timer> (ej. image test.png 128 500000)")
    print("  exit                      (Salir)")
    print("\nMapa de Memoria (MMIO):")
    print("  0x00000 - 0x1FFFF : RAM (Entrada y Salida)")
    print("  0x20000 - 0x2007C : Registros RISC-V (x0 - x31)")
    print("  0x30000           : LEDs")
    print("  0x30004           : HEX (6 displays, enteros en decimal)")
    print("  0x40000           : CTRL (Bit 0: Start, Bit 1: Reset)")
    print("  0x40004           : STATUS (Bit 0: Busy, Bit 1: Done, Bit 2: Timeout)")
    print("  0x40008           : TIMER_LIMIT")
    print("  0x4000C           : THRESHOLD")
    print("========================\n")

    try:
        while True:
            cmd = input("Sprint3> ").strip().split()
            if not cmd:
                continue

            op = cmd[0].lower()

            if op == 'exit':
                break
            
            elif op == 'write' and len(cmd) == 3:
                try:
                    addr = int(cmd[1], 0)
                    raw_val = cmd[2]
                    
                    # Si es en los HEX, manejar conversión decimal a BCD
                    if addr == 0x30004:
                        if raw_val.lower().startswith('0x'):
                            val = int(raw_val, 16)
                        else:
                            val = decimal_a_bcd(int(raw_val, 10))
                    else:
                        val = int(raw_val, 0)
                        
                    jtag_fpga.write_value_to_fpga(conn, addr, val)
                    print(f"Wrote a 0x{addr:08X} (valor enviado: 0x{val:08X})")
                except ValueError:
                    print("Formato inválido. Usa enteros o hex (0x...).")
            
            elif op == 'read' and len(cmd) >= 2:
                try:
                    addr = int(cmd[1], 0)
                    val = jtag_fpga.read_value_from_fpga(conn, addr)
                    
                    # Mostrar formato amigable si es el HEX
                    if addr == 0x30004:
                        dec_val = bcd_a_decimal(val)
                        print(f"Read from 0x{addr:08X}: HEX display = {dec_val} (raw: 0x{val:08X})")
                    else:
                        print(f"Read from 0x{addr:08X}: 0x{val:08X} ({val})")

                    # Verificar valor esperado si se proporcionó
                    if len(cmd) == 3:
                        expected = int(cmd[2], 0)
                        # Si es HEX y el esperado no tiene 0x, asumimos decimal
                        if addr == 0x30004 and not cmd[2].startswith('0x'):
                            expected = decimal_a_bcd(expected)
                            
                        if val == expected:
                            print("MATCH: El valor coincide.")
                        else:
                            print(f"MISMATCH: Se esperaba 0x{expected:08X} y se obtuvo 0x{val:08X}.")
                except ValueError:
                    print("Dirección o valor inválido.")
            
            elif op == 'image' and len(cmd) == 4:
                try:
                    path = Path(cmd[1])
                    th = int(cmd[2], 0)
                    tmr = int(cmd[3], 0)
                    run_image_flow(conn, path, th, tmr)
                except ValueError:
                    print("Formato inválido para umbral o timer.")
            
            else:
                print("Comando no reconocido o argumentos incorrectos.")
    
    except KeyboardInterrupt:
        print("\nSaliendo...")
    
    finally:
        conn.close()
        print("Conexión cerrada.")

if __name__ == "__main__":
    logging.basicConfig(level=logging.WARNING, format="|%(levelname)s| %(message)s")
    main()