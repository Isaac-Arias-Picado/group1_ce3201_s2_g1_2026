import socket
import argparse
import os
import atexit
import logging
try:
    import readline

except ImportError:
    import pyreadline3 as readline

# Ancho fijo del bus vJTAG (coincide con vjtag_interface DW(32)).
DATA_WIDTH = 32
ADDR_WIDTH = 32
MAX_VAL = (1 << DATA_WIDTH) - 1
MAX_ADDR = (1 << ADDR_WIDTH) - 1
HEX_PADDING = DATA_WIDTH // 4

# Estado del puente vjtag_bus_bridge (READ a esta dirección, fuera del mapa MMIO)
STATUS_ADDR       = 0xFFFFFFF0
STATUS_BUSY       = 0x1   # hay una transacción en vuelo
STATUS_QUEUE_FULL = 0x2   # hay un comando en cola: no enviar otro
STATUS_OVERRUN    = 0x4   # sticky: se perdieron comandos desde el reset

HOST = 'localhost'
PORT = 2540
SOCKET_TIMEOUT = 10.0
HISTORY_FILE = os.path.expanduser("~/.jtag_fpga_history")

def load_history():
    if hasattr(readline, "read_history_file"):
        try:
            readline.read_history_file(HISTORY_FILE)
        except FileNotFoundError:
            pass
        except Exception:
            pass

def save_history():
    if hasattr(readline, "write_history_file"):
        try:
            readline.write_history_file(HISTORY_FILE)
        except Exception:
            pass

atexit.register(save_history)

def open_connection(host_addr, server_port):
    try:
        s = socket.socket(socket.AF_INET, socket.SOCK_STREAM)
        s.settimeout(SOCKET_TIMEOUT)
        s.connect((host_addr, server_port))
        logging.info(f"Connected to server {host_addr}:{server_port}")
        return s
    except socket.timeout:
        logging.error(f"Connection to {host_addr}:{server_port} timed out.")
        return None
    except ConnectionRefusedError:
        logging.error(f"Connection to {host_addr}:{server_port} refused. Is the TCL server running?")
        return None
    except Exception as e:
        logging.error(f"Could not connect to server: {e}")
        return None

def write_value_to_fpga(conn, address, int_value_to_write):
    if conn is None:
        logging.error("No connection to server. Cannot write.")
        return
    try:
        bin_addr = format(address, f'0{ADDR_WIDTH}b')
        bin_data = format(int_value_to_write, f'0{DATA_WIDTH}b')
        request = f"WRITE {bin_addr} {bin_data}\n"

        logging.debug(f"Python sending write request: {request.strip()}")
        conn.sendall(request.encode())
    except socket.timeout:
        logging.error("Socket timeout during write operation.")
    except Exception as e:
        logging.error(f"Failed to send data: {e}")

def read_value_from_fpga(conn, address):
    if conn is None:
        logging.error("No connection to server. Cannot read.")
        return None
    try:
        bin_addr = format(address, f'0{ADDR_WIDTH}b')
        request = f"READ {bin_addr}\n"

        logging.debug(f"Python sending read request: {request.strip()}")
        conn.sendall(request.encode())

        response_bytes = b''
        conn.settimeout(SOCKET_TIMEOUT)
        while True:
            try:
                chunk = conn.recv(1)
                if not chunk:
                    logging.error("Connection closed by server while waiting for read response.")
                    return None
                response_bytes += chunk
                if chunk == b'\n':
                    break
            except socket.timeout:
                logging.error(f"Socket timeout while waiting for full {DATA_WIDTH}-bit read response line.")
                if response_bytes:
                    logging.warning("Partial response received before timeout.")
                    break
                return None

        response_hex = response_bytes.decode().strip()
        logging.info(f"Python received raw {DATA_WIDTH}-bit hex response: '{response_hex}'")
        if not response_hex:
            logging.error("Received empty or incomplete response from server.")
            return None
        try:
            return int(response_hex, 16)
        except ValueError:
            logging.error(f"Could not parse {DATA_WIDTH}-bit hex string '{response_hex}' to integer.")
            return None
    except socket.timeout:
        logging.error("Socket timeout during sending read command.")
        return None
    except Exception as e:
        logging.error(f"Failed to read data: {e}")
        return None

def read_bridge_status(conn):
    """Lee el estado del puente. Devuelve el entero o None si falla."""
    return read_value_from_fpga(conn, STATUS_ADDR)

def wait_bridge_ready(conn, retries=100):
    """Espera a que la cola del puente esté libre antes de enviar un comando.
    Así un comando nunca llega con la cola llena y no se descarta."""
    for _ in range(retries):
        status = read_bridge_status(conn)
        if status is None:
            return False
        if not (status & STATUS_QUEUE_FULL):
            return True
    logging.error("El puente sigue con la cola llena; comando no enviado.")
    return False

def parse_integer_argument(arg_str, arg_name="argument"):
    if arg_str is None:
        return None
    try:
        return int(arg_str, 0)
    except ValueError:
        logging.error(f"Invalid format for {arg_name}: '{arg_str}'. Must be an integer.")
        return None

def set_verbosity(level_str):
    logger = logging.getLogger()
    if level_str == "quiet":
        logger.setLevel(logging.ERROR)
        logging.error("Verbosity set to QUIET.")
    elif level_str == "normal":
        logger.setLevel(logging.INFO)
        logging.info("Verbosity set to NORMAL.")
    elif level_str == "debug":
        logger.setLevel(logging.DEBUG)
        logging.debug("Verbosity set to DEBUG.")
    else:
        logging.error("Unknown verbosity level. Use 'quiet', 'normal', or 'debug'.")

def main_loop(conn):
    print(f"\nJTAG Command Processor ({DATA_WIDTH}-bit)")
    print("Available commands: write <address> <value>, read <address> <expected>, status, verbose <quiet|normal|debug>, history, exit")
    print(f"Values should be 0-{MAX_VAL}. Use Up/Down arrows for command history.\n")

    try:
        while True:
            user_input = input(f"JTAG-{DATA_WIDTH}bit> ").strip()
            parts = user_input.split()

            if not parts:
                continue

            command = parts[0].lower()

            if command == 'exit':
                break

            elif command == 'verbose':
                if len(parts) == 2:
                    set_verbosity(parts[1].lower())
                else:
                    current_level = logging.getLevelName(logging.getLogger().getEffectiveLevel())
                    logging.info(f"Current verbosity: {current_level}. Usage: verbose <quiet|normal|debug>")

            elif command == 'write':
                if len(parts) != 3:
                    logging.error("Usage: write <address> <value>")
                    continue

                address = parse_integer_argument(parts[1], "address")
                value_to_write = parse_integer_argument(parts[2], "value")

                if address is None or value_to_write is None:
                    continue

                if not (0 <= address <= MAX_ADDR):
                    logging.error(f"Address ({address}) out of {ADDR_WIDTH}-bit range (0-{MAX_ADDR}).")
                    continue

                if not (0 <= value_to_write <= MAX_VAL):
                    logging.error(f"Value to write ({value_to_write}) out of {DATA_WIDTH}-bit range (0-{MAX_VAL}).")
                    continue

                logging.info(f"Executing WRITE: Address=0x{address:X}, Value={value_to_write} (0x{value_to_write:0{HEX_PADDING}x})")
                if not wait_bridge_ready(conn):
                    continue
                write_value_to_fpga(conn, address, value_to_write)

            elif command == 'read':
                if len(parts) != 3:
                    logging.error("Usage: read <address> <expected_value>")
                    continue

                address = parse_integer_argument(parts[1], "address")
                expected_value = parse_integer_argument(parts[2], "expected_value")

                if address is None or expected_value is None:
                    continue

                if not (0 <= expected_value <= MAX_VAL):
                    logging.error(f"Expected value ({expected_value}) out of {DATA_WIDTH}-bit range (0-{MAX_VAL}).")
                    continue

                logging.info(f"Executing READ: Address=0x{address:X}, Expecting=0x{expected_value:0{HEX_PADDING}x}")
                if not wait_bridge_ready(conn):
                    continue
                actual_value = read_value_from_fpga(conn, address)

                if actual_value is None:
                    logging.error("Failed to get actual value from FPGA.")
                    continue

                logging.info(f"Value actually read from FPGA: {actual_value} (0x{actual_value:0{HEX_PADDING}x})")

                if actual_value == expected_value:
                    logging.info("MATCH: Read value matches expected value.")
                else:
                    logging.warning(f"MISMATCH: Expected 0x{expected_value:0{HEX_PADDING}x}, Got 0x{actual_value:0{HEX_PADDING}x}.")

            elif command == 'status':
                status = read_bridge_status(conn)
                if status is None:
                    logging.error("Failed to read bridge status from FPGA.")
                    continue

                busy       = bool(status & STATUS_BUSY)
                queue_full = bool(status & STATUS_QUEUE_FULL)
                overrun    = bool(status & STATUS_OVERRUN)
                logging.info(f"Bridge status: 0x{status:0{HEX_PADDING}x} | busy={int(busy)} queue_full={int(queue_full)} overrun={int(overrun)}")
                if queue_full:
                    logging.warning("Cola llena: el próximo comando esperará a que se libere.")
                if overrun:
                    logging.warning("Overrun registrado: se perdieron comandos desde el último reset.")

            elif command == 'history':
                if hasattr(readline, "get_current_history_length"):
                    logging.info("Command History:")
                    for i in range(1, readline.get_current_history_length() + 1):
                        item = readline.get_history_item(i)
                        if item:
                           logging.info(f"  {i}: {item}")
                else:
                    logging.info("Readline history not fully available.")

            else:
                logging.error(f"Unknown command: '{command}'. Type 'exit' to quit.")

    except KeyboardInterrupt:
        pass
    finally:
        if conn:
            conn.close()
            logging.info("Connection closed.")

if __name__ == "__main__":
    parser = argparse.ArgumentParser(description="JTAG Client for FPGA communication.")
    parser.add_argument(
        "-dw", "--data_width",
        type=int,
        default=32,
        choices=[8, 16, 32, 64],
        help="Data width in bits for vJTAG operations (default: 32)."
    )
    parser.add_argument(
        "-q", "--quiet",
        action="store_const", const=logging.ERROR, dest="verbosity",
        help="Set verbosity to quiet (only errors)."
    )
    parser.add_argument(
        "-v", "--verbose",
        action="store_const", const=logging.DEBUG, dest="verbosity",
        help="Set verbosity to debug (all messages)."
    )
    parser.set_defaults(verbosity=logging.INFO)

    args = parser.parse_args()

    DATA_WIDTH = args.data_width
    MAX_VAL = (1 << DATA_WIDTH) - 1
    HEX_PADDING = DATA_WIDTH // 4

    logging.basicConfig(level=args.verbosity, format='|%(levelname)s| %(message)s')

    logging.info(f"Script configured for {DATA_WIDTH}-bit data width.")

    if os.name != 'nt':
        logging.debug("Attempting to load readline history.")
        load_history()
    else:
        logging.info("For command history on Windows, try installing 'pyreadline3'.")

    conn = open_connection(HOST, PORT)
    if conn is None:
        logging.error("Exiting due to connection failure.")
        exit(1)

    main_loop(conn)
