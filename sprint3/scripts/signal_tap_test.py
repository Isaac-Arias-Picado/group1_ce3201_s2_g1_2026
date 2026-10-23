import sys
import time

import jtag_fpga as j

REG_LEDR, REG_HEX = 0x30000, 0x30004
REG_X1, REG_X2, REG_X5 = 0x20004, 0x20008, 0x20014
REG_CTRL, REG_STATUS = 0x40000, 0x40004
REG_TIMER, REG_TH = 0x40008, 0x4000C

modo = sys.argv[1] if len(sys.argv) > 1 else "colision"   # "colision" o "timeout"

conn = j.open_connection("localhost", 2540)
if conn is None:
    sys.exit(1)

def w(addr, val):
    j.write_value_to_fpga(conn, addr, val)

def r(addr):
    return j.read_value_from_fpga(conn, addr)

# Configuración
w(REG_LEDR, 0x000)
w(REG_X1, 0x00000)                    # base de entrada
w(REG_X2, 0x10000)                    # base de salida
w(REG_X5, 0)                          # limpia el contador de la corrida anterior
w(REG_TH, 128)
w(REG_TIMER, 1000 if modo == "timeout" else 5_000_000)
time.sleep(0.2)

input(f"[{modo}] Enter para continuar")

w(REG_CTRL, 1)
if modo == "colision":
    for k in range(10):
        w(REG_LEDR, 1 << k)

time.sleep(0.2)
st = r(REG_STATUS)
x5 = r(REG_X5)
print(f"STATUS=0x{st:X}  busy={st & 1}  done={(st >> 1) & 1}  timeout={(st >> 2) & 1}  x5={x5}")

if st & 0x2:
    w(REG_LEDR, 0x3FF)                # done: todos encendidos
elif st & 0x4:
    w(REG_LEDR, 0x201)                # timeout: solo LEDR9 y LEDR0
conn.close()