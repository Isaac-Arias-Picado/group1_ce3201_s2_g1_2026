# Arquitectura — Sprint 3: custom logic y comunicación con host PC

CE 3201 — Taller de Diseño Digital · Tarjeta DE10-Standard · Reloj base 50 MHz

---

## 1. Diagrama de bloques

```text
 Host PC (Python)                                  FPGA (DE10-Standard)
┌───────────────┐   USB    ┌──────────┐   ┌──────────────────────────────────────────┐
│ jtag_fpga.py  │◄────────►│ jtag_    │◄──┤ vjtag_interface (tck)                    │
│ (cliente)     │  TCP     │ server   │   │      │  IR / DR / jtag_write_toggle      │
└───────────────┘  2540    │ .tcl     │   │      ▼                                   │
                           └──────────┘   │ vjtag_bus_bridge (tck ⇄ CLOCK_50)        │
                                          │      │  cola 1 + estado 0xFFFFFFF0        │
                                          │      ▼                                   │
                                          │ bus_arbiter  ◄── custom_logic (FSM)      │
                                          │      │         prioridad: vJTAG > FSM   │
                                          │      ▼                                   │
                                          │ mmio_router  (decodificación + RAZ/WI)   │
                                          │  ├─ ram_128kb        0x00000–0x1FFFF     │
                                          │  ├─ regfile_32       0x20000–0x2007C     │
                                          │  ├─ led_hex_driver   0x30000 / 0x30004   │
                                          │  └─ control_regs     0x40000–0x4000C     │
                                          │        └─ hw_timer (cuenta con busy)     │
                                          └──────────────────────────────────────────┘
```

Relojes: `tck` (vJTAG, generado por el IP) y `CLOCK_50` (50 MHz). El único cruce de dominio es el puente.

---

## 2. Managers y subordinates

| Rol | Bloque | Prioridad | Descripción |
|-----|--------|-----------|-------------|
| Manager | vJTAG (vía `vjtag_bus_bridge`) | Alta (fija) | Escrituras y lecturas del host |
| Manager | `custom_logic` (FSM) | Baja | Lee píxeles, escribe resultados y registros |
| Subordinate | `ram_128kb` | — | Imagen de entrada y salida |
| Subordinate | `regfile_32` | — | x0–x31 y registros de configuración |
| Subordinate | `led_hex_driver` | — | LEDR y HEX |
| Subordinate | `control_regs` | — | CTRL, STATUS, TIMER_LIMIT, THRESHOLD |

Todos los subordinates usan el handshake `valid/ready`. Un manager mantiene `addr`, `wdata` y `we` estables mientras `ready = 0`.

---

## 3. Convención de registros x0–x31

El PDF exige documentar y justificar qué registro cumple qué función.

| Registro | Uso en este diseño | Justificación |
|----------|--------------------|---------------|
| x0 | Cero cableado | Escrituras ignoradas (requisito AC 4). |
| x1 | `input_base` = 0x00000 | La FSM lee la dirección base de la imagen de entrada desde aquí al inicio (estado LATCH). |
| x2 | `output_base` = 0x10000 | Igual que x1 para la imagen de salida. |
| x3 | Valor del píxel leído | La ALU solo recibe operandos del banco de registros. Guardar el píxel aquí permite restar `P − TH` sin acceso directo a memoria. |
| x4 | Umbral `TH` | Se copia desde THRESHOLD (0x4000C) al inicio para que la ALU lo lea desde el banco. |
| x5 | Contador de píxeles procesados | Se actualiza en cada escritura y permite leer el avance desde el host. |
| x6–x30 | Libres | Sin uso en esta versión. |
| x31 | Libre | Sin uso en esta versión. |

El ICD original reservaba x3 como contador y x31 como telemetría. Se decidió usar x3 para el píxel y x5 para el contador, porque la ALU necesita el píxel en un registro del banco y no en un contador.

---

## 4. Temporizador (`hw_timer`)

- Cuenta ciclos de 50 MHz **solo mientras `busy = 1`**.
- `start` (CTRL[0]) limpia el contador y el flag de timeout.
- `soft_reset` (CTRL[1]) limpia el contador y el flag de timeout.
- Cuando `count == TIMER_LIMIT`, `timeout` queda en 1 y se mantiene así (sticky) hasta el siguiente `start` o `soft_reset`.
- `timeout` alimenta `fsm_block` en el árbitro, que bloquea solo a la FSM. El host (vJTAG) sigue teniendo acceso al bus.
- La FSM aborta al recibir `timeout` en cualquier estado y regresa a IDLE.

---

## 5. Árbitro de bus (`bus_arbiter`)

- **Prioridad fija:** si vJTAG y la FSM piden el bus al mismo tiempo, gana vJTAG (AC 2).
- **`fsm_locked`:** registro interno que mantiene el bus para la FSM mientras el subordinate no ha respondido (`fsm_locked <= grant_fsm & ~bus_ready`). Así vJTAG no interrumpe una transacción en vuelo.
- **`fsm_block`:** desactiva las peticiones de la FSM después de un timeout sin afectar a vJTAG (AC 8).
- **Backpressure:** si `bus_ready = 0`, el manager activo mantiene dirección, dato y `we` (AC 1).

---

## 6. Puente vJTAG (`vjtag_bus_bridge`)

El puente cruza los datos entre `tck` y `CLOCK_50` con un protocolo request/ack por toggles.

- **tck → CLOCK_50:** `req_t` cambia de valor al emitir una transacción. Los registros `t_addr`, `t_wdata` y `t_we` se mantienen estables mientras la transacción está en vuelo. Se sincronizan con 3 flip-flops en el dominio `CLOCK_50`.
- **CLOCK_50 → tck:** `ack_c` cambia cuando el bus acepta la transacción. La lectura `rdata_c` se captura en el dominio `tck` solo cuando cambia `ack`.
- **Cola de un espacio:** un comando puede estar en vuelo y otro en cola. Un tercero con la cola llena se descarta y activa `overrun` (sticky).
- **Lecturas:** se disparan al entrar en IR = READ (valor 2). El dato queda en `jtag_data_in`, que `vjtag_interface` expone en DR2.
- **Estado del puente:** una lectura a la dirección reservada `0xFFFFFFF0` devuelve `{overrun, queue_full, busy}` y no genera transacción en el bus (ver ICD §7.4).

Limitación conocida: el puente lanza el comando en el siguiente flanco de `tck` después de que cambia el toggle de escritura. En hardware siempre hay flancos posteriores (el host manda BYPASS al final), pero el testbench debe incluir flancos de cierre para ejecutar el último comando.

---

## 7. Decodificador MMIO (`mmio_router`)

| Rango | Destino | Comportamiento |
|-------|---------|----------------|
| 0x00000–0x1FFFF | RAM | Lectura/escritura normal |
| 0x20000–0x2007C | Regfile | Lectura/escritura normal |
| 0x30000 | LEDR | Escritura y lectura |
| 0x30004 | HEX | Escritura y lectura |
| 0x40000–0x4000C | Registros de control | Ver ICD §5 |
| Otros | — | **RAZ** en lectura (`rdata = 0`, `ready = 1`); **WI** en escritura (descartada, `ready = 1`) |

Ninguna dirección no mapeada bloquea el bus (AC 7).

---

## 8. FSM de binarización (`custom_logic`)

Estados: IDLE → LATCH → READ_REQ → READ_WAIT → WRITE_PIX → ALU → WRITE_REQ → WRITE_WAIT → (siguiente píxel o FINISH). ABORT se alcanza desde cualquier estado si hay `timeout`.

- **LATCH:** copia x1 y x2 (bases) y escribe TH en x4.
- **READ_REQ / READ_WAIT:** lee el píxel de la RAM por el bus.
- **WRITE_PIX:** guarda el píxel en x3.
- **ALU:** calcula `x3 − x4` con la ALU de 32 bits y captura el bit N.
- **WRITE_REQ / WRITE_WAIT:** escribe `255` si `N = 0` (P ≥ TH) o `0` si `N = 1` (P < TH), y avanza el contador.
- **FINISH:** `done` se activa durante un ciclo y `done_sticky` queda en 1. Ocurre después de procesar 16384 píxeles (AC 9).

El binarizado usa la resta completa de 32 bits. Con P y TH en el rango [0, 255], el signo del resultado indica correctamente si P < TH.

---

## 9. Decisiones de diseño y desviaciones

| Tema | Decisión | Motivo |
|------|----------|--------|
| Ancho del dato vJTAG | 32 bits por defecto | Un píxel ocupa una palabra de 32 bits, y TIMER_LIMIT y THRESHOLD son de 32. El PDF indica 8 bits por defecto en `jtag_fpga.py`; ver `results.md` §8. |
| `mmio_ready` del regfile | Baja a 0 solo cuando el host escribe y la FSM escribe al mismo tiempo | Evita que la escritura del host reciba el dato de la FSM. Lecturas siempre listas. |
| Cola del puente | Un espacio | Evita pérdida con dos comandos seguidos sin ampliar el hardware. |
| Dirección de estado | `0xFFFFFFF0` | Está fuera del mapa MMIO, no choca con subordinates, y el IR de 2 bits ya estaba completo. |
| Comparación del umbral | Resta de 32 bits, bit N | Suficiente con P y TH en [0, 255]. |
