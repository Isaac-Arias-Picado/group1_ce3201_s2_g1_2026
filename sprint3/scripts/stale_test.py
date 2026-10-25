import jtag_fpga
import random

HOST, PORT = "localhost", 2540
ADDR_A = 0x20018   # un registro escribible; x6 si es un registro libre
ADDR_B = 0x2001C
N = 2000

def run(conn, addr, n, delay_s=0.0):
    import time
    mismatches = 0
    stale = 0
    prev = None
    for i in range(n):
        expected = random.getrandbits(32)
        jtag_fpga.write_value_to_fpga(conn, addr, expected)
        if delay_s:
            time.sleep(delay_s)
        got = jtag_fpga.read_value_from_fpga(conn, addr)
        if got != expected:
            mismatches += 1
            if prev is not None and got == prev:
                stale += 1   # firma del bug: devuelve la lectura anterior
        prev = expected
    return mismatches, stale

conn = jtag_fpga.open_connection(HOST, PORT)
try:
    for delay in (0.0, 0.01, 0.1):
        m, s = run(conn, ADDR_A, N, delay)
        print(f"delay={delay:>5}s  errores={m}/{N}  stale={s}")
finally:
    conn.close()