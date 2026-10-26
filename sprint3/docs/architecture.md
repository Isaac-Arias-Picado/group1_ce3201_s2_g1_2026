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

### 2.1 Diagramas de bloques de los subordinates

`[N]` = ancho de la señal en bits.

**`regfile_32`**

```text
                   ┌────────────────────────┐
        clk [1] ──►│                        │──► mmio_ready [1]
      rst_n [1] ──►│                        │──► mmio_rdata [32]
                   │                        │
  mmio_addr [7] ──►│                        │──► rs1_data [32]
mmio_wdata [32] ──►│                        │──► rs2_data [32]
    mmio_we [1] ──►│                        │
 mmio_valid [1] ──►│       regfile_32       │
                   │       DATA_W=32        │
  fsm_waddr [5] ──►│                        │
 fsm_wdata [32] ──►│                        │
     fsm_we [1] ──►│                        │
                   │                        │
    rs1_idx [5] ──►│                        │
    rs2_idx [5] ──►│                        │
                   └────────────────────────┘
```

**`register_nb`** (se instancia 31 veces dentro de `regfile_32`, x1–x31)

```text
             ┌────────────────────────┐
  clk [1] ──►│                        │──► q [32]
rst_n [1] ──►│      register_nb       │
             │        WIDTH=32        │
   we [1] ──►│                        │
   d [32] ──►│                        │
             └────────────────────────┘
```

**`ram_128kb`** (doble puerto, ver §9 sobre el puerto B)

```text
                      ┌──────────────────────────┐
           clk [1] ──►│                          │──► a_ready [1]
         rst_n [1] ──►│                          │──► a_rdata [32]
                      │                          │
       a_addr [17] ──►│                          │──► b_rdata [32]
      a_wdata [32] ──►│        ram_128kb         │
          a_we [1] ──►│  DATA_W=32  DEPTH=32768  │
       a_valid [1] ──►│                          │
                      │                          │
b_waddr_raddr [15] ──►│                          │
      b_wdata [32] ──►│                          │
          b_we [1] ──►│                          │
                      └──────────────────────────┘
```

**`led_hex_driver`**

```text
                   ┌────────────────────────┐
        clk [1] ──►│                        │──► ledr_ready [1]
      rst_n [1] ──►│                        │──► ledr_rdata [32]
                   │                        │
 ledr_valid [1] ──►│                        │──► hex_ready [1]
    ledr_we [1] ──►│     led_hex_driver     │──► hex_rdata [32]
ledr_wdata [32] ──►│     sin parámetros     │
                   │                        │──► ledr_out [10]
  hex_valid [1] ──►│                        │──► hex_out [24]
     hex_we [1] ──►│                        │
 hex_wdata [32] ──►│                        │
                   └────────────────────────┘
```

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
| x5 | Contador de píxeles completados | Se limpia a 0 al llegar `start` (estado IDLE). Tras cada píxel confirmado por `ready`, se escribe `k` (el número de píxeles completados) un ciclo después, desde `x5_pending`. Vale 16384 al terminar. Tras un timeout, vale el número real de píxeles escritos. |
| x6–x30 | Libres | Sin uso en esta versión. |
| x31 | Libre | Sin uso en esta versión. |

El ICD original reservaba x3 como contador y x31 como telemetría. Se decidió usar x3 para el píxel y x5 para el contador, porque la ALU necesita el píxel en un registro del banco y no en un contador. Un índice de píxel no distingue entre 0 y 1 píxel procesado, por eso x5 cuenta píxeles completados.

---

## 4. Temporizador (`hw_timer`)

```text
                    ┌────────────────────────┐
         clk [1] ──►│                        │──► count [32]
       rst_n [1] ──►│                        │──► timeout [1]
                    │        hw_timer        │
       start [1] ──►│        WIDTH=32        │
  soft_reset [1] ──►│                        │
        busy [1] ──►│                        │
timer_limit [32] ──►│                        │
                    └────────────────────────┘
```

`[N]` = ancho de la señal en bits.

- Cuenta ciclos de 50 MHz **solo mientras `busy = 1`**.
- `start` (CTRL[0]) limpia el contador y el flag de timeout.
- `soft_reset` (CTRL[1]) limpia el contador y el flag de timeout.
- Cuando `count == TIMER_LIMIT`, `timeout` queda en 1 y se mantiene así (sticky) hasta el siguiente `start` o `soft_reset`.
- `timeout` alimenta `fsm_block` en el árbitro, que bloquea solo a la FSM. El host (vJTAG) sigue teniendo acceso al bus.
- La FSM aborta al recibir `timeout` en cualquier estado y regresa a IDLE.

---

## 5. Árbitro de bus (`bus_arbiter`)

```text
                    ┌────────────────────────┐
         clk [1] ──►│                        │──► vjtag_ready [1]
       rst_n [1] ──►│                        │──► vjtag_rdata [32]
                    │                        │
 vjtag_addr [32] ──►│                        │──► fsm_ready [1]
vjtag_wdata [32] ──►│                        │──► fsm_rdata [32]
    vjtag_we [1] ──►│                        │
 vjtag_valid [1] ──►│                        │──► bus_addr [32]
                    │      bus_arbiter       │──► bus_wdata [32]
   fsm_addr [32] ──►│  ADDR_W=32  DATA_W=32  │──► bus_we [1]
  fsm_wdata [32] ──►│                        │──► bus_valid [1]
      fsm_we [1] ──►│                        │
   fsm_valid [1] ──►│                        │
   fsm_block [1] ──►│                        │
                    │                        │
   bus_ready [1] ──►│                        │
  bus_rdata [32] ──►│                        │
                    └────────────────────────┘
```

`[N]` = ancho de la señal en bits.

- **Prioridad fija:** si vJTAG y la FSM piden el bus al mismo tiempo, gana vJTAG (AC 2).
- **`fsm_locked`:** registro interno que mantiene el bus para la FSM mientras el subordinate no ha respondido (`fsm_locked <= grant_fsm & ~bus_ready`). Así vJTAG no interrumpe una transacción en vuelo.
- **`fsm_block`:** desactiva las peticiones de la FSM después de un timeout sin afectar a vJTAG (AC 8).
- **Backpressure:** si `bus_ready = 0`, el manager activo mantiene dirección, dato y `we` (AC 1).

---

## 6. Puente vJTAG (`vjtag_bus_bridge`)

```text
                         ┌────────────────────────┐
              tck [1] ──►│                        │──► jtag_data_in [32]
             aclr [1] ──►│                        │──► jtag_overrun [1]
                         │                        │
              clk [1] ──►│                        │──► bus_addr [32]
            rst_n [1] ──►│                        │──► bus_wdata [32]
                         │    vjtag_bus_bridge    │──► bus_we [1]
            ir_in [2] ──►│      AW=32  DW=32      │──► bus_valid [1]
jtag_write_toggle [1] ──►│                        │
       jtag_addr [32] ──►│                        │
   jtag_data_out [32] ──►│                        │
                         │                        │
        bus_ready [1] ──►│                        │
       bus_rdata [32] ──►│                        │
                         └────────────────────────┘
```

`[N]` = ancho de la señal en bits. `jtag_addr` usa `AW` bits y `jtag_data_out` / `jtag_data_in` usan `DW` bits (valores por defecto mostrados).

El puente cruza los datos entre `tck` y `CLOCK_50` con un protocolo request/ack por toggles.

- **tck → CLOCK_50:** `req_t` cambia de valor al emitir una transacción. Los registros `t_addr`, `t_wdata` y `t_we` se mantienen estables mientras la transacción está en vuelo. Se sincronizan con 3 flip-flops en el dominio `CLOCK_50`.
- **CLOCK_50 → tck:** `ack_c` cambia cuando el bus acepta la transacción. La lectura `rdata_c` se captura en el dominio `tck` solo cuando cambia `ack`.
- **Cola de un espacio:** un comando puede estar en vuelo y otro en cola. Un tercero con la cola llena se descarta y activa `overrun` (sticky).
- **Lecturas:** se disparan al entrar en IR = READ (valor 2). El dato queda en `jtag_data_in`, que `vjtag_interface` expone en DR2.
- **Estado del puente:** una lectura a la dirección reservada `0xFFFFFFF0` devuelve `{overrun, queue_full, busy}` y no genera transacción en el bus (ver ICD §7.4).

Limitación conocida: el puente lanza el comando en el siguiente flanco de `tck` después de que cambia el toggle de escritura. En hardware siempre hay flancos posteriores (el host manda BYPASS al final), pero el testbench debe incluir flancos de cierre para ejecutar el último comando.

---

## 7. Decodificador MMIO (`mmio_router`)

```text
                   ┌────────────────────────┐
  mgr_addr [32] ──►│                        │──► mgr_ready [1]
 mgr_wdata [32] ──►│                        │──► mgr_rdata [32]
     mgr_we [1] ──►│                        │
  mgr_valid [1] ──►│                        │──► ram_valid [1]
                   │                        │
  ram_ready [1] ──►│                        │──► regs_valid [1]
 ram_rdata [32] ──►│                        │
                   │                        │──► ledr_valid [1]
 regs_ready [1] ──►│      mmio_router       │
regs_rdata [32] ──►│  ADDR_W=32  DATA_W=32  │──► hex_valid [1]
                   │                        │
 ledr_ready [1] ──►│                        │──► ctrl_valid [1]
ledr_rdata [32] ──►│                        │
                   │                        │
  hex_ready [1] ──►│                        │
 hex_rdata [32] ──►│                        │
                   │                        │
 ctrl_ready [1] ──►│                        │
ctrl_rdata [32] ──►│                        │
                   └────────────────────────┘
```

`[N]` = ancho de la señal en bits.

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

```text
                       ┌────────────────────────────────────────────┐
            clk [1] ──►│                                            │──► busy [1]
          rst_n [1] ──►│                                            │──► done [1]
                       │                                            │
          start [1] ──►│                                            │──► addr [32]
     soft_reset [1] ──►│                                            │──► wdata [32]
     threshold [32] ──►│                                            │──► we [1]
        timeout [1] ──►│                                            │──► valid [1]
                       │                                            │
          ready [1] ──►│                custom_logic                │──► rs1_idx [5]
         rdata [32] ──►│  ADDR_W=32  DATA_W=32  TOTAL_PIXELS=16384  │──► rs2_idx [5]
                       │                                            │
      rs1_data [32] ──►│                                            │──► reg_waddr [5]
      rs2_data [32] ──►│                                            │──► reg_wdata [32]
                       │                                            │──► reg_we [1]
    alu_result [32] ──►│                                            │
alu_flags [flags_t] ──►│                                            │──► alu_src_a [32]
                       │                                            │──► alu_src_b [32]
                       │                                            │──► alu_op [alu_op_t]
                       └────────────────────────────────────────────┘
```

`[N]` = ancho de la señal en bits. `flags_t` y `alu_op_t` son tipos de `alu_types_pkg`.

Estados: IDLE → LATCH → READ_REQ → READ_WAIT → WRITE_PIX → ALU → WRITE_REQ → (READ_REQ para el siguiente píxel, o FINISH al completar 16384). ABORT se alcanza desde cualquier estado activo si hay `timeout`.

- **IDLE:** al llegar `start` (y sin `soft_reset`), escribe 0 en x5 y pasa a LATCH.
- **LATCH:** copia x1 y x2 (bases) y escribe TH en x4.
- **READ_REQ / READ_WAIT:** lee el píxel de la RAM por el bus. `READ_WAIT` captura `rdata` en `pixel_reg` cuando `ready = 1`.
- **WRITE_PIX:** guarda el píxel en x3.
- **ALU:** calcula `x3 − x4` con la ALU de 32 bits y captura el bit N.
- **WRITE_REQ:** presenta `valid` y `we` hasta que `ready` confirma la escritura del píxel (`255` si `N = 0`, o `0` si `N = 1`). En ese mismo ciclo incrementa `pixel_idx` y activa `x5_pending`. No hay estado de espera posterior.
- **x5_pending:** registro (no estado) que vale 1 en el ciclo siguiente a cada confirmación de `WRITE_REQ`. Mientras vale 1, fuerza `reg_we = 1`, `reg_waddr = 5` y `reg_wdata = pixel_idx`, sin importar en qué estado esté la FSM. Así x5 se escribe aunque el timeout llegue en ese mismo ciclo. Está fuera del camino combinacional de `ready`, para no crear un lazo con `fsm_ready` (ver §9). Solo `soft_reset` lo cancela.
- **FINISH:** `done` se activa durante un ciclo y `done_sticky` queda en 1. Ocurre después de procesar 16384 píxeles (AC 9).
- **soft_reset:** desde cualquier estado lleva la FSM a IDLE y limpia `pixel_idx`. No está dibujado en el diagrama para no saturarlo.

Diagrama de estados (las transiciones usan las condiciones de `custom_logic.sv`):

```mermaid
stateDiagram-v2
    [*] --> IDLE

    IDLE --> LATCH: start && !soft_reset
    note right of IDLE
        Al start: x5 ← 0
    end note

    LATCH --> READ_REQ: !timeout
    LATCH --> ABORT: timeout
    note right of LATCH
        x1, x2 ← bases
        x4 ← TH
    end note

    READ_REQ --> READ_WAIT: !timeout
    READ_REQ --> ABORT: timeout
    note right of READ_REQ
        valid=1, we=0
    end note

    READ_WAIT --> WRITE_PIX: ready
    READ_WAIT --> ABORT: timeout
    note right of READ_WAIT
        captura rdata en pixel_reg
    end note

    WRITE_PIX --> ALU: !timeout
    WRITE_PIX --> ABORT: timeout
    note right of WRITE_PIX
        x3 ← pixel_reg
    end note

    ALU --> WRITE_REQ: !timeout
    ALU --> ABORT: timeout
    note right of ALU
        x3 − x4, captura bit N
    end note

    WRITE_REQ --> READ_REQ: ready && pixel_idx != 16383
    WRITE_REQ --> FINISH: ready && pixel_idx == 16383
    WRITE_REQ --> ABORT: timeout
    note right of WRITE_REQ
        valid=1, we=1 hasta ready
        al ready: pixel_idx ← pixel_idx + 1
        y x5_pending ← 1 (registro, no estado)
    end note

    FINISH --> IDLE
    note right of FINISH
        done = 1 (un ciclo)
        done_sticky = 1
    end note

    ABORT --> IDLE
```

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
| Contador x5 | Limpio en IDLE; se escribe un ciclo después de cada confirmación (`x5_pending`) con `pixel_idx` | Un índice no distingue 0 de 1 píxel procesado. Escribir x5 directamente desde `ready` creaba un lazo combinacional `fsm_ready → write_done → reg_we → mmio_ready → bus_ready → fsm_ready`, que Quartus reportó. Con el registro, el lazo desaparece. |
| Fase de escritura | Una sola (`WRITE_REQ`), sin estado de espera posterior | Evita la doble escritura del mismo píxel. Cada píxel tarda un ciclo menos que en la versión anterior. |
| Puerto B de `ram_128kb` | Implementado en RTL; en `top_level` no tiene carga (`b_we = 0`, `b_rdata` sin conectar), así que Quartus lo reduce a Simple Dual Port | Pendiente: conectar el puerto B a una carga real o documentar la limitación. Ver `results.md` §5. |