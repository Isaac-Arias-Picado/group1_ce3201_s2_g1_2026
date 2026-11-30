import argparse
import logging
import shlex
import sys
from pathlib import Path

import run_system as rs
import jtag_fpga

SCRIPT_DIR = Path(__file__).resolve().parent
DEFAULT_THRESHOLD = 128

NORMAL = "normal"
SIN_HIST = "sin_hist"
FIRMWARES = {
    NORMAL: rs.DEFAULT_FIRMWARE,
    SIN_HIST: rs.DEFAULT_FIRMWARE.with_name("firmware_sin_hist_pure.hex"),
}

REGISTERS = {
    "imem": rs.IMEM_BASE,
    "img_in": rs.IMG_IN_BASE,
    "img_out": rs.IMG_OUT_BASE,
    "hist": rs.HIST_BASE,
    "ledr": rs.REG_LEDR,
    "hex": rs.REG_LEDR + 4,
    "ctrl": rs.REG_CTRL,
    "status": rs.REG_STATUS,
    "threshold": rs.REG_TH,
    "img_size": rs.REG_IMG_SIZE,
}

HELP = """Comandos:
  write <dir> <valor>   escribe una palabra     (ej. write threshold 128)
  read <dir>            lee una palabra         (ej. read 0x50004)
  status                estado del CPU y del puente
  start                 arranca el CPU
  reset                 soft reset del CPU
  firmware [nombre]     muestra el firmware elegido, o elige y carga normal / sin_hist
  image <ruta> [th]     procesa una imagen completa con el firmware elegido (th = 128)
  help                  muestra esta ayuda
  exit                  salir
<dir> puede ser un número (decimal o 0x...) o un nombre:"""

STUCK_HINT = ("El puente vJTAG no responde. Presione KEY[0] y vuelva a escribir "
              "threshold e img_size.")


def print_help():
    print(HELP)
    for name, address in REGISTERS.items():
        print(f"  {name:<10} 0x{address:05X}")


def parse_number(text, limit):
    value = int(text, 0)
    if not 0 <= value <= limit:
        raise ValueError(f"'{text}' fuera de rango (0 a 0x{limit:X})")
    return value


def parse_address(text):
    if text.lower() in REGISTERS:
        return REGISTERS[text.lower()]
    return parse_number(text, jtag_fpga.MAX_ADDR)


def bridge_status(conn):
    status = jtag_fpga.read_bridge_status(conn)
    if status is None:
        raise IOError("no se pudo leer el estado del puente; revise el servidor Tcl")
    return status


def write_word(conn, address, value):
    if bridge_status(conn) & jtag_fpga.STATUS_QUEUE_FULL:
        print(f"Escritura no enviada: la cola del puente está llena. {STUCK_HINT}")
        return
    jtag_fpga.write_value_to_fpga(conn, address, value)
    print(f"Escrito 0x{value:08X} ({value}) en 0x{address:05X}")
    if bridge_status(conn) & jtag_fpga.STATUS_BUSY:
        print(f"AVISO: la escritura sigue pendiente. {STUCK_HINT}")


def read_word(conn, address):
    value = rs.read_word(conn, address)
    pending = bridge_status(conn) & jtag_fpga.STATUS_BUSY
    print(f"0x{address:05X} = 0x{value:08X} ({value})")
    if pending:
        print(f"AVISO: el dato puede ser anterior. {STUCK_HINT}")


def show_status(conn):
    bridge = bridge_status(conn)
    busy = int(bool(bridge & jtag_fpga.STATUS_BUSY))
    queue_full = int(bool(bridge & jtag_fpga.STATUS_QUEUE_FULL))
    overrun = int(bool(bridge & jtag_fpga.STATUS_OVERRUN))
    print(f"Puente: busy={busy} queue_full={queue_full} overrun={overrun}")
    if busy:
        print(f"CPU: no se puede leer. {STUCK_HINT}")
        return
    status = rs.read_word(conn, rs.REG_STATUS)
    if bridge_status(conn) & jtag_fpga.STATUS_BUSY:
        print(f"CPU: no se puede leer. {STUCK_HINT}")
        return
    cpu_busy = int(bool(status & rs.ST_BUSY))
    cpu_done = int(bool(status & rs.ST_DONE))
    print(f"CPU: busy={cpu_busy} done={cpu_done}")


def load_selected_firmware(conn, name):
    """Escribe en la IMEM el firmware indicado. Si el CPU esta ocupado, primero lo reinicia."""
    words = rs.load_firmware(FIRMWARES[name])
    rs.ensure_idle(conn)
    rs.write_block(conn, rs.IMEM_BASE, words, 0.0, "firmware")
    rs.verify_samples(conn, rs.IMEM_BASE, words, "firmware")


def select_firmware(conn, name, state):
    if bridge_status(conn) & (jtag_fpga.STATUS_BUSY | jtag_fpga.STATUS_QUEUE_FULL):
        print(f"No se puede cargar el firmware. {STUCK_HINT}")
        return
    try:
        load_selected_firmware(conn, name)
    except RuntimeError as exc:
        print(f"Firmware no cargado: {exc}")
        return
    state["firmware"] = name
    print(f"Firmware '{name}' cargado. Use 'start' o 'image' para ejecutarlo.")


def run_image(path, threshold, host, port, firmware):
    """Ejecuta el flujo de run_system.py sobre una imagen. Devuelve True si es correcta."""
    if not path.exists() and (SCRIPT_DIR / path).exists():
        path = SCRIPT_DIR / path
    argv = [str(path), "--threshold", str(threshold), "--host", host, "--port", str(port),
            "--firmware", str(FIRMWARES[firmware])]
    if firmware == SIN_HIST:
        argv.append("--sin-histograma")
    try:
        return rs.main(argv) == 0
    except SystemExit:
        return False


def execute(conn, command, args, host, port, state):
    """Ejecuta un comando y devuelve la conexión que queda abierta."""
    if command == "write" and len(args) == 2:
        write_word(conn, parse_address(args[0]), parse_number(args[1], jtag_fpga.MAX_VAL))
    elif command == "read" and len(args) == 1:
        read_word(conn, parse_address(args[0]))
    elif command == "status" and not args:
        show_status(conn)
    elif command == "start" and not args:
        write_word(conn, rs.REG_CTRL, rs.CTRL_START)
    elif command == "reset" and not args:
        write_word(conn, rs.REG_CTRL, rs.CTRL_SOFT_RESET)
    elif command == "firmware" and not args:
        print(f"Firmware elegido: {state['firmware']} (opciones: {', '.join(FIRMWARES)})")
    elif command == "firmware" and len(args) == 1 and args[0].lower() in FIRMWARES:
        select_firmware(conn, args[0].lower(), state)
    elif command == "image" and len(args) in (1, 2):
        threshold = parse_number(args[1], 255) if len(args) == 2 else DEFAULT_THRESHOLD
        if bridge_status(conn) & (jtag_fpga.STATUS_BUSY | jtag_fpga.STATUS_QUEUE_FULL):
            print(f"No se puede procesar la imagen. {STUCK_HINT}")
            return conn
        # run_system abre su propia conexión y el servidor simulado atiende una a la vez
        conn.close()
        try:
            ok = run_image(Path(args[0]), threshold, host, port, state["firmware"])
            print("Imagen CORRECTA" if ok else
                  "Imagen INCORRECTA o no procesada (con SW[0] = 1 la imagen no termina sola)")
        except Exception as exc:
            print(f"Imagen INCORRECTA o no procesada: {exc}")
        finally:
            conn = jtag_fpga.open_connection(host, port)
    elif command == "help" and not args:
        print_help()
    else:
        print("Comando no reconocido o argumentos incorrectos. Escriba 'help'.")
    return conn


def main(argv=None):
    parser = argparse.ArgumentParser(description="Consola del proyecto final vía vJTAG")
    parser.add_argument("--host", default=jtag_fpga.HOST)
    parser.add_argument("--port", type=int, default=jtag_fpga.PORT)
    parser.add_argument("--firmware", choices=FIRMWARES, default=NORMAL,
                        help="firmware que usa 'image' (no se carga hasta usarlo)")
    options = parser.parse_args(argv)
    state = {"firmware": options.firmware}

    conn = jtag_fpga.open_connection(options.host, options.port)
    if conn is None:
        print("No se pudo conectar. Verifique que el servidor Tcl esté abierto.")
        return 1

    print_help()
    try:
        while conn is not None:
            try:
                parts = shlex.split(input("rv32i> "), posix=False)
                if not parts:
                    continue
                command = parts[0].lower()
                if command == "exit":
                    break
                args = [part.strip("\"'") for part in parts[1:]]
                conn = execute(conn, command, args, options.host, options.port, state)
            except (ValueError, OSError) as exc:
                print(f"Error: {exc}")
    except (KeyboardInterrupt, EOFError):
        print()
    finally:
        if conn is not None:
            conn.close()
    return 0 if conn is not None else 1


if __name__ == "__main__":
    logging.basicConfig(level=logging.WARNING, format="|%(levelname)s| %(message)s")
    sys.exit(main())
