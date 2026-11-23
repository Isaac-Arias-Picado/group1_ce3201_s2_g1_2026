# Arquitectura — Proyecto Final: Microcontrolador RV32I

CE 3201 — Taller de Diseño Digital · Tarjeta DE10-Standard · Reloj base 50 MHz

**Equipo:** Isaac Arias, Josue Perez
**Profesores:** K. Calderón, R. García

---

## 1. Diagrama de bloques general

La Figura 1 del enunciado es conceptual; este diagrama refleja la implementación. Los anchos de bus se indican entre corchetes.

```mermaid
%%{init: {'flowchart': {'curve': 'stepBefore'}}}%%
graph LR
    subgraph HOST["Dominio tck (vJTAG)"]
        PC_Host["Host PC - Python"]
        VJ["vJTAG IP"]
        VIF["vjtag_interface"]
    end

    BR["vjtag_bus_bridge (CDC)"]

    subgraph SYS["system_top - dominio sys_clk (50 MHz o paso a paso)"]
        CPU["rv32i_cpu (Harvard)"]
        ARB["bus_arbiter - vJTAG > Data > Fetch, lock"]
        MMIO["mmio_router - decodificación y permisos"]
        RI["ram_m10k IMEM 2048x32"]
        RIN["ram_m10k IMG_IN 16384x32"]
        ROUT["ram_m10k IMG_OUT 16384x32"]
        RH["ram_m10k HIST 256x32"]
        LH["registros LEDR [9:0] / HEX [31:0]"]
        CR["control_regs - CTRL, STATUS, THRESHOLD, IMG_SIZE"]
    end

    PC_Host -->|"USB"| VJ
    VJ -->|"TDI/TDO"| VIF
    VIF -->|"addr[31:0], data[31:0]"| BR
    BR -->|"Manager vJTAG: addr[31:0], wdata[31:0], we, valid / ready, rdata[31:0]"| ARB
    CPU -->|"Fetch: imem_addr[31:0], imem_valid / imem_ready, imem_rdata[31:0]"| ARB
    CPU -->|"Data: dmem_addr[31:0], dmem_wdata[31:0], dmem_we, dmem_valid / dmem_ready, dmem_rdata[31:0]"| ARB
    ARB -->|"bus_addr[31:0], bus_wdata[31:0], bus_we, bus_valid, bus_mgr_id[1:0]"| MMIO
    MMIO -->|"valid / ready, rdata[31:0]"| RI
    MMIO -->|"valid / ready, rdata[31:0]"| RIN
    MMIO -->|"valid / ready, rdata[31:0]"| ROUT
    MMIO -->|"valid / ready, rdata[31:0]"| RH
    MMIO -->|"valid / ready, rdata[31:0]"| LH
    MMIO -->|"valid / ready, rdata[31:0]"| CR
    CR -->|"start / soft_reset: reset del CPU y cpu_run"| CPU
```

Relojes: `tck` (generado por el IP vJTAG) y `sys_clk`, que es `CLOCK_50` en modo automático o un flanco por pulsación de `KEY[1]` en modo paso a paso (sección 11). El único cruce de dominio es `vjtag_bus_bridge`.

`addr`, `wdata` y `we` de cada manager llegan al árbitro y de ahí a todos los subordinados; el router solo decide qué `valid` se activa y de quién vuelven `ready` y `rdata`.

---

## 2. Managers y subordinates

| Rol | Bloque | Prioridad | Descripción |
|-----|--------|-----------|-------------|
| Manager | vJTAG (vía `vjtag_bus_bridge`) | 1 (más alta) | Carga de firmware e imagen, configuración, lectura de resultados |
| Manager | `rv32i_cpu`: bus de datos | 2 | `lw` / `sw` |
| Manager | `rv32i_cpu`: bus de instrucciones | 3 | Fetch (solo lectura) |
| Subordinate | `ram_m10k` (instrucciones) | — | Programa (2048 instrucciones) |
| Subordinate | `ram_m10k` (imagen entrada) | — | 16384 palabras |
| Subordinate | `ram_m10k` (imagen salida) | — | 16384 palabras |
| Subordinate | `ram_m10k` (histograma) | — | 256 contadores de 32 bits |
| Subordinate | Registros LEDR y HEX (`system_top`) | — | 10 LEDs y 6 displays |
| Subordinate | `control_regs` | — | CTRL, STATUS, THRESHOLD e IMG_SIZE |

Todos los subordinates usan el handshake `valid/ready`. Un manager mantiene `addr`, `wdata` y `we` estables mientras `ready = 0`.

### 2.1 Interfaz Harvard del CPU y protocolo ready/valid

El CPU expone dos buses físicos independientes, con los mismos puertos que exige el README del testbench del docente (`tests/rv32i_prof`). Esos puertos no cambian, por lo que el testbench se usa sin modificar el DUT. Además tiene dos salidas de observación, `dbg_pc` y `dbg_state`, que usa el modo paso a paso (sección 11).

| Bus | Señal | Dirección (desde el CPU) | Operación |
|---|---|---|---|
| Instrucciones | `imem_valid` | salida | Pide un fetch (solo en el estado FETCH) |
| Instrucciones | `imem_addr[31:0]` | salida | PC |
| Instrucciones | `imem_ready` | entrada | La memoria entregó la instrucción |
| Instrucciones | `imem_rdata[31:0]` | entrada | Instrucción leída |
| Datos | `dmem_valid` | salida | Pide una transacción (solo en MEM_READ / MEM_WRITE) |
| Datos | `dmem_addr[31:0]` | salida | Dirección de `lw` / `sw` |
| Datos | `dmem_we` | salida | 1 = `sw`, 0 = `lw` |
| Datos | `dmem_wdata[31:0]` | salida | Dato de `sw` |
| Datos | `dmem_ready` | entrada | La memoria aceptó la escritura o entregó el dato |
| Datos | `dmem_rdata[31:0]` | entrada | Dato de `lw` |

El bus de instrucciones solo lee: no tiene `we` ni `wdata`. El protocolo es el mismo `valid/ready` del Sprint 3: el manager sube `valid` con `addr`/`wdata`/`we` y los mantiene estables hasta el ciclo en que `ready = 1`; la transacción se completa en ese flanco. Una lectura de M10K responde un ciclo después de `valid` (`ready` registrado); una escritura responde en el mismo ciclo.

**Congelamiento (AC 3):** el CPU solo se detiene si tiene una transacción en curso en un bus (`valid = 1`) y ese bus responde `ready = 0`. FETCH espera `imem_ready` y MEM_READ / MEM_WRITE esperan `dmem_ready`. Si un bus no tiene transacción en curso, su `ready` no afecta al CPU: en un multiciclo nunca hay transacciones simultáneas en ambos buses, y el estado actual solo mira el `ready` del bus que está usando.

---

## 3. Diagramas de bloques por módulo

`[N-1:0]` = rango de bits de la señal (N bits). `[0:0]` = señal de 1 bit.

### 3.1 `rv32i_cpu` (Top Level del CPU)

```text
                       ┌──────────────────────────────┐
          clk [0:0] ──►│                              │──► imem_valid [0:0]
        reset [0:0] ──►│                              │──► imem_addr [31:0]
                       │                              │
   imem_ready [0:0] ──►│                              │──► dmem_valid [0:0]
 imem_rdata [31:0] ──►│         rv32i_cpu            │──► dmem_addr [31:0]
                       │                              │──► dmem_we [0:0]
   dmem_ready [0:0] ──►│                              │──► dmem_wdata [31:0]
 dmem_rdata [31:0] ──►│                              │
                       │                              │──► illegal_instruction [0:0]
                       │                              │──► dbg_pc [31:0]
                       │                              │──► dbg_state [3:0]
                       └──────────────────────────────┘
```

### 3.2 `control_unit` (FSM multiciclo)

```text
                       ┌──────────────────────────────┐
          clk [0:0] ──►│                              │──► ctrl [struct]
        rst_n [0:0] ──►│                              │──► current_state [3:0]
                       │                              │
       opcode [6:0] ──►│                              │
       funct3 [2:0] ──►│        control_unit          │
  funct7_bit5 [0:0] ──►│                              │
                       │                              │
      i_ready [0:0] ──►│                              │
      d_ready [0:0] ──►│                              │
                       └──────────────────────────────┘
```

`i_ready` y `d_ready` solo intervienen en la transición de estado. Las salidas `ctrl` dependen únicamente del estado y de la instrucción (sección 7).

**`ctrl_signals_t` (struct packed, 16 bits):**

| Campo | Ancho | Descripción |
|-------|-------|-------------|
| `pc_write` | 1 | Habilita actualización del PC |
| `ir_write` | 1 | Habilita carga del IR |
| `pc_src` | 2 | 00: PC+4, 01: JAL (PC+imm), 10: JALR |
| `reg_write` | 1 | Habilita escritura al regfile |
| `wb_src` | 2 | 00: ALU, 01: memoria, 10: PC+4, 11: inmediato (LUI) |
| `alu_src_a` | 2 | 00: PC, 01: rs1 |
| `alu_src_b` | 2 | 00: rs2, 01: inmediato, 10: constante 4 |
| `alu_op` | 4 | Operación de la ALU (`alu_op_t`) |
| `mem_write` | 1 | Estado de escritura a memoria: el PC avanza solo con `dmem_ready` |

### 3.3 `datapath`

```text
                       ┌──────────────────────────────┐
          clk [0:0] ──►│                              │──► imem_addr [31:0]
        rst_n [0:0] ──►│                              │
                       │                              │──► dmem_addr [31:0]
     ctrl [struct] ──►│                              │──► dmem_wdata [31:0]
 current_state [3:0] ►│                              │──► dmem_we [0:0]
                       │           datapath           │
   imem_ready [0:0] ──►│                              │──► opcode [6:0]
 imem_rdata [31:0] ──►│                              │──► funct3 [2:0]
                       │                              │──► funct7_bit5 [0:0]
   dmem_ready [0:0] ──►│                              │──► illegal_opcode [0:0]
 dmem_rdata [31:0] ──►│                              │──► pc_out [31:0]
                       └──────────────────────────────┘
```

PC, IR y el latch del dato leído (`dmem_rdata_lat`) son registros `always_ff` propios del datapath. La bandera `zero` de la ALU se usa internamente para decidir los saltos.

### 3.4 `alu` (adaptada del Sprint 1)

Copia de `sprint1/src/alu.sv` con `WIDTH` de 8 a 32 y las operaciones `SLT` y `SLTU` nuevas; `alu_op_t` pasa de 3 a 4 bits en `alu_types_pkg.sv`.

```text
                       ┌──────────────────────────────┐
     src_a [31:0] ──►│                              │──► result [31:0]
     src_b [31:0] ──►│             alu              │──► flags [3:0]
        op [3:0] ──►│          WIDTH=32            │      {Z, N, C, V}
                       └──────────────────────────────┘
```

### 3.5 `regfile_32` (adaptado del Sprint 3)

```text
                       ┌──────────────────────────────┐
          clk [0:0] ──►│                              │──► rs1_data [31:0]
        rst_n [0:0] ──►│                              │──► rs2_data [31:0]
                       │                              │
       wr_idx [4:0] ──►│        regfile_32            │
     wr_data [31:0] ──►│        DATA_W=32             │
        wr_en [0:0] ──►│                              │
                       │                              │
      rs1_idx [4:0] ──►│                              │
      rs2_idx [4:0] ──►│                              │
                       └──────────────────────────────┘
```

Adaptación del banco del Sprint 3: se eliminó el puerto MMIO (acceso directo del host al banco), que no existe en el mapa del proyecto, junto con su lógica de arbitraje con la FSM. Conserva la estructura del Sprint 3: x0 constante en 0 y x1–x31 como 31 instancias de `register_nb`, que se reutiliza sin cambios desde `sprint3/src/`. Dos puertos de lectura combinacional y uno de escritura (writeback del CPU).

### 3.6 `register_nb` (se instancia 31 veces dentro de `regfile_32`)

```text
                       ┌──────────────────────────────┐
          clk [0:0] ──►│                              │──► q [31:0]
        rst_n [0:0] ──►│                              │
                       │        register_nb           │
            we [0:0] ──►│          WIDTH=32            │
         d [31:0] ──►│                              │
                       └──────────────────────────────┘
```

Implementa los registros x1–x31 del banco; x0 no es un registro (lee 0 siempre).

### 3.7 `bus_arbiter`

```text
                       ┌──────────────────────────────┐
          clk [0:0] ──►│                              │──► vjtag_ready [0:0]
        rst_n [0:0] ──►│                              │──► vjtag_rdata [31:0]
                       │                              │
   vjtag_addr [31:0] ►│                              │──► data_ready [0:0]
  vjtag_wdata [31:0] ►│                              │──► data_rdata [31:0]
      vjtag_we [0:0] ►│                              │
   vjtag_valid [0:0] ►│                              │──► fetch_ready [0:0]
                       │         bus_arbiter          │──► fetch_rdata [31:0]
    data_addr [31:0] ►│                              │
   data_wdata [31:0] ►│                              │──► bus_addr [31:0]
       data_we [0:0] ►│                              │──► bus_wdata [31:0]
    data_valid [0:0] ►│                              │──► bus_we [0:0]
                       │                              │──► bus_valid [0:0]
   fetch_addr [31:0] ►│                              │──► bus_mgr_id [1:0]
   fetch_valid [0:0] ►│                              │
                       │                              │
     bus_ready [0:0] ►│                              │
    bus_rdata [31:0] ►│                              │
                       └──────────────────────────────┘
```

### 3.8 `mmio_router`

```text
                       ┌──────────────────────────────┐
   mgr_addr [31:0] ──►│                              │──► mgr_ready [0:0]
      mgr_we [0:0] ──►│                              │──► mgr_rdata [31:0]
   mgr_valid [0:0] ──►│                              │
     mgr_id [1:0] ──►│                              │──► imem_valid [0:0]
      cpu_run [0:0] ►│         mmio_router          │──► img_in_valid [0:0]
                       │                              │──► img_out_valid [0:0]
  <sub>_ready [0:0] ×7 ►│                              │──► hist_valid [0:0]
 <sub>_rdata [31:0] ×7 ►│                              │──► ledr_valid [0:0]
                       │                              │──► hex_valid [0:0]
                       │                              │──► ctrl_valid [0:0]
                       └──────────────────────────────┘
  <sub> = imem, img_in, img_out, hist, ledr, hex, ctrl
```

### 3.9 `ram_m10k`

```text
                       ┌──────────────────────────────┐
          clk [0:0] ──►│                              │──► ready [0:0]
        rst_n [0:0] ──►│                              │──► rdata [31:0]
      addr [AW-1:0] ──►│         ram_m10k             │
     wdata [31:0] ──►│   DEPTH, AW, INIT_FILE       │
         we [0:0] ──►│                              │
      valid [0:0] ──►│                              │
                       └──────────────────────────────┘
```

### 3.10 `control_regs`

```text
                       ┌──────────────────────────────┐
          clk [0:0] ──►│                              │──► ready [0:0]
        rst_n [0:0] ──►│                              │──► rdata [31:0]
      reg_idx [2:0] ──►│                              │
     wdata [31:0] ──►│        control_regs          │──► start [0:0]
         we [0:0] ──►│                              │──► soft_reset [0:0]
      valid [0:0] ──►│                              │──► done_sticky [0:0]
       busy [0:0] ──►│                              │
                       └──────────────────────────────┘
```

`reg_idx` es `bus_addr[4:2]`. THRESHOLD e IMG_SIZE no tienen salida física: el firmware los lee por el bus.

---

## 4. Uso de registros en el firmware

Asignación real de `sprint4/firmware/firmware.s`:

| Registro | Uso | Cómo se carga |
|----------|-----|---------------|
| x0 | Cero cableado | Escrituras ignoradas |
| x5 | Base IMG_IN = `0x10000` | `lui` |
| x6 | Base IMG_OUT = `0x20000` | `lui` |
| x7 | Base HIST = `0x30000` | `lui` |
| x8 | Base CTRL = `0x50000` | `lui` |
| x17 | Base LEDR/HEX = `0x40000` | `lui` |
| x9 | Número de píxeles (IMG_SIZE) | `lw 0x10(x8)` |
| x10 | Umbral TH | `lw 0x0C(x8)` |
| x11 | Desplazamiento en bytes del píxel actual (i × 4) | `addi` en cada iteración |
| x12 | Límite en bytes (IMG_SIZE × 4) | `slli` |
| x13 | Dirección calculada (base + desplazamiento) | `add` |
| x14 | Valor del píxel | `lw` |
| x15 | Dirección en HIST (etapa B) o valor de salida 0/255 (etapa C) | `slli` + `add` / `addi` |
| x16 | Límite de la etapa A, contador del histograma y valor de STATUS | `addi` / `lw` |

Las bases MMIO se cargan con `lui` (AC 2): las pseudoinstrucciones `li` del código fuente se ensamblan como un único `lui` porque los 12 bits bajos son 0.

---

## 5. Mapa de memoria (MMIO)

| Rango | Destino | Host | CPU | Tamaño |
|-------|---------|------|-----|--------|
| 0x00000–0x01FFF | RAM Instrucciones | R/W (con CPU inactivo) | RO solo por fetch; por datos RAZ/WI | 8 KB (2048 instr.) |
| 0x10000–0x1FFFF | RAM Imagen Entrada | R/W | RO (WI) | 64 KB (16384 palabras) |
| 0x20000–0x2FFFF | RAM Imagen Salida | RO | R/W | 64 KB (16384 palabras) |
| 0x30000–0x303FC | RAM Histograma | RO | R/W | 1 KB (256 contadores) |
| 0x40000 | LEDR | R/W | R/W | 10 bits |
| 0x40004 | HEX | R/W | R/W | 32 bits (índice, sección 12) |
| 0x50000 | CTRL | R/W | RO | bit 0: start, bit 1: soft_reset (extensión) |
| 0x50004 | STATUS | RO | R/W | bit 0: busy, bit 1: done |
| 0x5000C | THRESHOLD | R/W | RO | 32 bits (0-255 útil) |
| 0x50010 | IMG_SIZE (extensión) | R/W | RO | número de píxeles a procesar |
| Otros (incl. 0x50008) | — | RAZ/WI | RAZ/WI | — |

**Protección:**
- **RO (WI):** escritura descartada silenciosamente, `ready = 1`.
- **RAZ:** lectura devuelve 0, `ready = 1`.

### 5.1 Extensiones a la Tabla 2

La Tabla 2 se implementa completa. Se agregan dos elementos, ambos dentro del bloque de registros de control y sin alterar ninguna dirección de la tabla:

| Extensión | Motivo |
|---|---|
| `IMG_SIZE` (0x50010) | AC 11 pide simular el sistema con una imagen reducida. El firmware lee el número de píxeles de este registro, así que el mismo `firmware.hex` procesa 64 píxeles en el E2E y 16384 en la placa. El host lo escribe junto con THRESHOLD. |
| `CTRL[1] = soft_reset` | Mecanismo de protección: como `start` se ignora mientras el CPU corre (sección 5.3), `soft_reset` es la única forma de abortar una ejecución desde el host. |

0x50008 no se usa: el temporizador del Sprint 3 (`hw_timer`, TIMER_LIMIT) no forma parte del mapa del proyecto y se retiró del diseño.

### 5.2 Implementación de los permisos (`mmio_router`)

El router recibe `bus_mgr_id` desde el árbitro y `cpu_run` desde `system_top`.

**Lecturas.** Se permiten salvo dos casos, que se tratan como direcciones no mapeadas (RAZ):

| Manager | Región | Resultado |
|---|---|---|
| Fetch | cualquier región distinta de instrucciones | RAZ (el CPU decodifica 0 como instrucción ilegal) |
| Datos | instrucciones (0x00000–0x01FFF) | RAZ: el CPU accede a esta región solo por su bus de instrucciones |

**Escrituras.** Solo si `wr_allowed = 1`:

| Región | Condición de escritura |
|---|---|
| Instrucciones | `mgr_id = VJTAG` **y** `cpu_run = 0` |
| Imagen entrada | `mgr_id = VJTAG` |
| Imagen salida, histograma | `mgr_id = DATA` |
| LEDR, HEX | `VJTAG` o `DATA` |
| CTRL, THRESHOLD, IMG_SIZE | `VJTAG` |
| STATUS | `DATA` |

**Write-Ignored sin bloqueo:** ante un acceso no permitido, el router no activa el `valid` del subordinado (la memoria no se modifica, porque todos los subordinados escriben solo con `valid && we`) y responde `ready = 1` con `rdata = 0`. El manager completa la transacción y continúa. El mismo mecanismo resuelve RAZ/WI para las direcciones no mapeadas.

**Regla de datos:** `rdata` solo es válido en lecturas, en el ciclo con `ready = 1`.

### 5.3 Control de ejecución (CTRL / STATUS, AC 7)

| Evento | Efecto |
|---|---|
| Host escribe `CTRL[0] = 1` con `busy = 0` | `cpu_run = 1` (`STATUS.busy`), `STATUS.done = 0` y reset del CPU durante un ciclo: el PC arranca en `0x0000_0000` |
| Host escribe `CTRL[0] = 1` con `busy = 1` | Se ignora |
| Firmware escribe `STATUS[1] = 1` | `STATUS.done = 1` y `cpu_run = 0` en el ciclo siguiente |
| Host escribe `CTRL[1] = 1` | Aborta: `cpu_run = 0`, `done = 0` y reset del CPU |

El reset del CPU proviene de un registro (`cpu_rst_q`), no de lógica combinacional, para no generar glitches en un reset asíncrono. Con `cpu_run = 0`, `system_top` fuerza `imem_valid = dmem_valid = 0`: al terminar, el CPU deja de pedir los buses y el control vuelve al host (AC 7).

**Protección durante la ejecución:**
- `start` con `busy = 1` se ignora. Reiniciar a mitad de ejecución dejaría la imagen de salida y el histograma a medias, y podría cortar una transacción en curso.
- La RAM de instrucciones no acepta escrituras del host mientras `cpu_run = 1`, así que el programa no cambia mientras se ejecuta.
- Imagen de entrada, THRESHOLD e IMG_SIZE sí se pueden escribir durante la ejecución, pero el resultado solo está definido si el host los configura antes de `start`. El script de Python (F-09) sigue ese orden.

### 5.4 Presupuesto de memoria

| Instancia | DEPTH | Bits de índice | M10K aprox. |
|---|---|---|---|
| Instrucciones | 2048 | 11 | 8 |
| Imagen entrada | 16384 | 14 | 64 |
| Imagen salida | 16384 | 14 | 64 |
| Histograma | 256 | 8 | 1 |
| **Total** | | | **≈137 de 553** |

Las cuatro son instancias del mismo módulo `ram_m10k`. El conteo real de la síntesis del sistema integrado (Quartus Prime Lite 25.1, `.fit.rpt`) es de 136 de 553 bloques M10K y 1 122 304 bits, que coincide con la suma de las cuatro memorias (`results.md`, sección 9.1).

---

## 6. Topología del bus y árbitro

Bus compartido con tres managers y siete subordinates. El árbitro elige un manager por ciclo; el router decodifica la dirección y aplica los permisos.

### 6.1 Prioridad fija: `vJTAG > datos > fetch`

- **vJTAG primero:** el host debe poder cargar memorias, configurar registros y consultar STATUS en cualquier momento, sin depender de que el firmware libere el bus. Es la única colisión que ocurre en la práctica (el host consulta STATUS mientras corre el firmware). Su costo para el CPU es un stall de pocos ciclos, que el protocolo `valid/ready` ya absorbe.
- **Datos antes que fetch:** en un multiciclo los dos buses del CPU nunca piden a la vez (la CU solo activa `imem_valid` en FETCH y `dmem_valid` en MEM_READ / MEM_WRITE). El orden se define igual para que el hardware tenga un comportamiento especificado en toda combinación de entradas; datos primero termina la instrucción en curso antes de traer la siguiente.

**Independencia Harvard (AC 3):** el árbitro está fuera del CPU. El CPU conserva dos interfaces físicas separadas (sección 2.1), cada una con su propio `valid`, `ready` y `rdata`. El árbitro solo serializa el acceso al subsistema de memoria compartido: entrega `ready` únicamente al manager que tiene el grant, de modo que un stall en un bus nunca se refleja en el otro.

### 6.2 Lock de transacción

Una lectura de M10K tarda 2 ciclos, y la dirección debe mantenerse estable en ambos. El árbitro guarda el dueño del bus (`owner`) y activa `locked` mientras `bus_valid && !bus_ready`. Con `locked = 1` el grant no cambia, aunque llegue un manager de mayor prioridad.

Ejemplo: el CPU lee y el vJTAG llega a mitad de la lectura.

| Ciclo | data_valid | vjtag_valid | bus_ready | locked | grant |
|---|---|---|---|---|---|
| 0 | 1 | 0 | 0 | 0 | DATA |
| 1 | 1 | 1 | 1 | 1 | DATA (lock) |
| 2 | 0 | 1 | 1 | 0 | VJTAG |

Si el dueño bajara `valid` sin recibir `ready`, `bus_valid` cae a 0 y el lock se libera en el ciclo siguiente: el bus no puede quedar trabado.

### 6.3 Backpressure

`ready` se entrega solo al manager con grant; los demás ven `ready = 0` y se congelan manteniendo `addr`, `wdata` y `we`. `rdata` se difunde a todos porque solo lo consume quien recibe `ready = 1`. El bus de fetch no tiene `we` ni `wdata`: no puede escribir por construcción.

---

## 7. FSM de control (`control_unit`)

FSM de dos procesos: `always_ff` para el registro de estado y `always_comb` para el siguiente estado y las salidas. Estados: `FETCH → DECODE → {MEM_ADR, EXECUTE, BRANCH, JUMP, LUI}`, con retorno a `FETCH`. `FETCH` tiene stall si `i_ready = 0`; `MEM_READ` y `MEM_WRITE` tienen stall si `d_ready = 0`.

```mermaid
stateDiagram-v2
    [*] --> FETCH

    FETCH --> DECODE : i_ready
    FETCH --> FETCH : !i_ready (stall)

    DECODE --> MEM_ADR : lw / sw
    DECODE --> EXECUTE : R-Type / I-Type ALU
    DECODE --> BRANCH  : beq / bne / blt / bge
    DECODE --> JUMP    : jal / jalr
    DECODE --> LUI     : lui
    DECODE --> FETCH   : opcode inválido

    MEM_ADR --> MEM_READ  : lw
    MEM_ADR --> MEM_WRITE : sw

    MEM_READ --> MEM_WB   : d_ready
    MEM_READ --> MEM_READ : !d_ready (stall)

    MEM_WRITE --> FETCH     : d_ready
    MEM_WRITE --> MEM_WRITE : !d_ready (stall)

    MEM_WB  --> FETCH
    EXECUTE --> ALU_WB
    ALU_WB  --> FETCH
    BRANCH  --> FETCH
    JUMP    --> FETCH
    LUI     --> FETCH
```

**Descripción de estados:**

| Estado | Acción | Salidas de control |
|--------|--------|---------------------|
| FETCH | PC en `imem_addr`; espera `i_ready` | `ir_write=1` (el IR carga con `imem_ready`); `alu_op=ADD`, `pc_src=PC+4` |
| DECODE | Decodifica `opcode`/`funct3`/`funct7` | `alu_src_a=PC`, `alu_src_b=Imm` |
| MEM_ADR | Calcula `rs1 + imm` para `lw`/`sw` | `alu_src_a=rs1`, `alu_src_b=Imm`, `alu_op=ADD` |
| MEM_READ | Espera `d_ready` (stall); el dato se registra en `dmem_rdata_lat` | ALU en `rs1 + imm` (dirección estable durante el stall) |
| MEM_WB | Escribe el dato leído en `rd` | `reg_write=1`, `wb_src=Mem`, `pc_write=1` |
| MEM_WRITE | Espera `d_ready`; `dmem_we=1` | `mem_write=1`, `pc_write=1` (el PC avanza con `dmem_ready`) |
| EXECUTE | Configura la ALU según `funct3`/`funct7_bit5` | `alu_src_a=rs1`, `alu_src_b=rs2/Imm` |
| ALU_WB | Escribe `alu_result` en `rd`; mantiene la ALU configurada | `reg_write=1`, `wb_src=ALU`, `pc_write=1` |
| BRANCH | ALU en SUB (`beq`/`bne`) o SLT (`blt`/`bge`); el datapath decide `branch_taken` | `pc_write=1`, `alu_op` según `funct3` |
| JUMP | `JAL` → `PC+imm_J`; `JALR` → `(rs1+imm_I)&~1` | `reg_write=1`, `wb_src=PC+4` |
| LUI | Escribe `imm_U` en `rd` | `reg_write=1`, `wb_src=Imm` |

**Sin lazos combinacionales:**
- La decisión `branch_taken` se calcula en el datapath con `zero` y `funct3`, no en la CU. Así se rompe el ciclo `ctrl → ALU → zero → ctrl`.
- Las salidas `ctrl` no dependen de `i_ready` ni de `d_ready`. El datapath combina `ir_write` con `imem_ready` y `pc_write` con `dmem_ready` (solo cuando `mem_write = 1`). Si `ctrl` dependiera de los `ready`, se formaría el lazo `ready → ctrl → dirección → router → ready` a través del sistema.

```systemverilog
// datapath.sv
always_comb begin
    unique case (funct3)
        F3_BEQ:  branch_taken = zero;    // SUB = 0
        F3_BNE:  branch_taken = ~zero;
        F3_BLT:  branch_taken = ~zero;   // SLT = 1
        F3_BGE:  branch_taken = zero;    // SLT = 0
        default: branch_taken = 1'b0;
    endcase
end
```

---

## 8. Subconjunto de 28 instrucciones RV32I

| Formato | Instrucciones | Estados de la FSM |
|---------|--------------|-------------------|
| R-Type (10) | `add, sub, and, or, xor, sll, srl, sra, slt, sltu` | FETCH → DECODE → EXECUTE → ALU_WB → FETCH |
| I-Type ALU (9) | `addi, andi, ori, xori, slli, srli, srai, slti, sltiu` | FETCH → DECODE → EXECUTE → ALU_WB → FETCH |
| I-Type Load (1) | `lw` | FETCH → DECODE → MEM_ADR → MEM_READ → MEM_WB → FETCH |
| S-Type (1) | `sw` | FETCH → DECODE → MEM_ADR → MEM_WRITE → FETCH |
| B-Type (4) | `beq, bne, blt, bge` | FETCH → DECODE → BRANCH → FETCH |
| J-Type (1) | `jal` | FETCH → DECODE → JUMP → FETCH |
| I-Type Jump (1) | `jalr` | FETCH → DECODE → JUMP → FETCH |
| U-Type (1) | `lui` | FETCH → DECODE → LUI → FETCH |

Instrucción inválida: activa `illegal_instruction` durante un ciclo (verificado por `test_rv32i.illegal`).

---

## 9. Jerarquía de módulos

```text
top_level.sv                  (Avance 3: pines DE10-Standard)
├── vjtag_interface.sv        (Sprint 3, ajustes menores de estilo)
├── vjtag_bus_bridge.sv       (Sprint 3, ajustes menores de estilo)
├── sync_double_flop.sv, edge_detector.sv   (Sprint 2, modo paso a paso)
├── ALTCLKCTRL                (habilitación de sys_clk)
├── hex_view.sv               (Avance 3, SW[1]: índice del firmware o estado y PC)
├── hex_display.sv            (Avance 3, decimal en HEX0 a HEX5)
└── system_top.sv
    ├── rv32i_cpu.sv
    │   ├── control_unit.sv   (cpu_pkg.sv, alu_types_pkg.sv)
    │   └── datapath.sv
    │       ├── regfile_32.sv (adaptado Sprint 3: sin puerto MMIO)
    │       │   └── register_nb.sv × 31 (Sprint 3, por referencia)
    │       ├── alu.sv        (adaptado Sprint 1)
    │       └── PC, IR, muxes, lógica de branch
    ├── bus_arbiter.sv        (adaptado Sprint 3: 3 managers + lock; bus_pkg.sv)
    ├── mmio_router.sv        (adaptado Sprint 3: Tabla 2 + permisos)
    ├── ram_m10k.sv × 4       (instrucciones, entrada, salida, histograma)
    ├── control_regs.sv       (adaptado Sprint 3: CTRL, STATUS, THRESHOLD, IMG_SIZE)
    └── registros LEDR / HEX
```

`system_top` es el sistema completo sin pines: es el DUT del E2E en simulación y lo instancia `top_level` en la placa.

---

## 10. Decisiones de diseño

| Tema | Decisión | Motivo |
|------|----------|--------|
| Arquitectura | Multiciclo Harvard | Menor complejidad, menos área y sin hazards de pipeline. Cumple AC 3. |
| Píxel | 1 palabra de 32 bits | Elimina byte-enable y shifts. Cabe en los M10K. |
| `x0` | Cableado a 0 en hardware | Estándar RISC-V. Simplifica writeback. |
| `funct7_bit5` | Puerto dedicado en la CU | Distingue ADD/SUB y SRL/SRA. |
| Branch | Decisión en el datapath, no en la CU | Rompe el lazo `ctrl ↔ zero`. Ver sección 7. |
| `ctrl` | Independiente de `i_ready`/`d_ready` | Evita un lazo combinacional a través del bus. Ver sección 7. |
| `dmem_we` | Derivado del estado `MEM_WRITE` en el datapath | Se mantiene estable durante todo el stall, como exige el protocolo. |
| `illegal_instruction` | Registrado en el top del CPU (pulso de 1 ciclo) | `test_rv32i.illegal` PASS. |
| Bus | Un solo bus compartido con árbitro de 3 managers | Reutiliza la infraestructura del Sprint 3; fetch y datos nunca colisionan en multiciclo. |
| Permisos | Aplicados en el router según `bus_mgr_id` | La matriz de la Tabla 2 queda en un solo bloque; las memorias no conocen el mapa. |
| IMEM por datos | RAZ/WI | La CPU solo accede a la RAM de instrucciones por su bus de instrucciones. |
| `start` | Reinicia el CPU (registrado) y se ignora con `busy = 1` | Cumple AC 7 y protege la ejecución. Ver sección 5.3. |
| Memorias | Un módulo `ram_m10k` parametrizable ×4 | Un solo diseño verificado; índice de palabra como puerto. |
| Paso a paso | Habilitación global de `sys_clk` | Una transacción `valid/ready` nunca queda a medias. Ver sección 11. |

---

## 11. Modo paso a paso (AC 4)

Se reutiliza el selector de modo del Sprint 2 (`sync_double_flop`, `edge_detector` y `advance = modo ? pulso : 1`), con la asignación de botones que pide el enunciado. Se implementa en `top_level` (Avance 3).

| Elemento | Función |
|---|---|
| `SW[0]` | Selector de modo, sincronizado con `sync_double_flop`. `0` = automático (50 MHz), `1` = paso a paso. |
| `KEY[1]` | Activo bajo. Pasa por `sync_double_flop` y `edge_detector`: cada pulsación genera un pulso de exactamente un ciclo de `CLOCK_50`, sin importar cuánto se mantenga presionado. |
| `advance` | `SW[0] ? pulso_KEY1 : 1'b1` |
| ALTCLKCTRL | Bloque de control de reloj de Intel con entrada de habilitación (`ena = advance`), libre de glitches. Su salida es `sys_clk`. |

**Un pulso = un ciclo de reloj.** En modo paso a paso `sys_clk` produce un único flanco por pulsación de `KEY[1]`. Ese reloj alimenta todo `system_top` (CPU, árbitro, router, memorias y registros) y el lado de bus de `vjtag_bus_bridge`. En modo automático `ena = 1` y `sys_clk` es `CLOCK_50`.

**Transacción `valid/ready` en curso.** Como manager y subordinados comparten `sys_clk`, entre dos pulsaciones no cambia ningún registro. `valid`, `addr`, `wdata`, `we`, el estado de la RAM (`rd_done`) y el lock del árbitro quedan congelados; `ready` es combinacional de ese estado congelado. La transacción avanza un ciclo por pulsación y se completa en el flanco en que `ready = 1`, exactamente igual que a 50 MHz. No existe una transacción "a medias": ninguna memoria puede escribir ni responder sin que el CPU vea el mismo flanco. Si el host vJTAG pide el bus en paso a paso, su lado tck sigue recibiendo comandos, pero la transacción en el bus también avanza solo con pulsaciones; por eso la carga de firmware e imagen se hace en modo automático.

**Observación del estado en HEX.** `rv32i_cpu` agrega dos salidas de observación, `dbg_pc` y `dbg_state` (los 13 puertos del testbench del docente no cambian). `top_level` las pasa por `hex_view`, que con `SW[1] = 1` entrega a `hex_display` el número `estado * 10000 + PC`:

| `SW[1]` | Displays |
|---|---|
| 0 | HEX5 a HEX0: índice de lectura del firmware, en decimal (sección 12). |
| 1 | HEX5-HEX4: estado de la FSM, `00` a `10` (orden de `state_t` en `cpu_pkg`). HEX3-HEX0: PC en bytes, `0000` a `8188`. |

Con `SW[0] = 1` y `SW[1] = 1`, cada pulsación de `KEY[1]` avanza un ciclo y se ve el cambio en los displays.

---

## 12. Índice en los displays HEX (AC 8)

En la etapa B, el firmware escribe en HEX (0x40004) el desplazamiento en bytes del píxel que está leyendo: `0x0000` a `0xFFFC` para 16384 píxeles. `top_level` conecta el registro a `hex_display`, que muestra el índice de lectura del píxel en decimal, de `000000` a `016383`, en HEX5 (más significativo) a HEX0.

**Justificación:** el desplazamiento en bytes ya está en un registro (x11) porque es lo que se suma a la base para el `lw`. Escribirlo directamente cuesta un solo `sw` por píxel. Calcular el índice de píxel en el firmware exigiría un `srli` extra por iteración (16384 instrucciones adicionales), así que la conversión se hace en hardware.

**`hex_display`:** toma el valor del registro HEX, descarta los dos bits bajos (división entre 4, que convierte el desplazamiento en bytes en índice de palabra) y usa los 18 bits siguientes, de modo que el mayor valor mostrable es 262143, que cabe en los seis dígitos. Convierte ese índice de binario a BCD con el método de desplazamiento y suma de 3, y decodifica cada dígito a siete segmentos (activo bajo). Es lógica combinacional, sin reloj. Los bits superiores del registro se ignoran. El decodificador `bcd2seven` del Sprint 3 no se reutiliza porque solo convierte un dígito BCD a siete segmentos y no realiza la conversión de binario a BCD.

---

## 13. Verificación

| Nivel | Herramienta | Cobertura | Evidencia |
|-------|-------------|-----------|-----------|
| ALU aislada | Cocotb + Verilator | 10 operaciones + flags | `sprint4/tests/cocotb/alu/` |
| Control Unit aislada | Cocotb + Verilator | 5 tests (stall, R-Type, lw, sw) | `sprint4/tests/cocotb/control_unit/` |
| Integración CPU | Cocotb + Verilator | 2 tests (smoke + stall) | `sprint4/tests/cocotb/rv32i_cpu/` |
| 28 instrucciones (testbench del docente) | Cocotb + Verilator, DUT = nuestro `rv32i_cpu` | 29/29 | `sprint4/tests/rv32i_prof/` vía `make rv32i_prof` |
| `mmio_router` | Cocotb + Verilator | Decodificación, permisos, RAZ/WI, stall (3 tests) | `sprint4/tests/cocotb/mmio_router/` |
| `bus_arbiter` | Cocotb + Verilator | Prioridad, lock bajo stall, fetch sin escritura (9 tests) | `sprint4/tests/cocotb/bus_arbiter/` |
| `ram_m10k` | Cocotb + Verilator | Latencia, INIT_FILE, WI sin valid (6 tests) | `sprint4/tests/cocotb/ram_m10k/` |
| Sistema E2E (AC 11) | Cocotb + Verilator | Firmware completo, stalls en ambos buses, reinicio con start y modelo de ciclos por instrucción y etapa (4 tests) | `sprint4/tests/cocotb/e2e/` |
| Sistema con colisiones host/CPU | Questa (ModelSim 2020.1) | Firmware con el host consultando STATUS durante la ejecución, protección de IMEM e IMG_OUT, stalls, reinicio | `sprint4/tests/sv/tb_system_top.sv` |
| Validación por mutación | Python + Cocotb | 11 defectos inyectados en el RTL, todos detectados | `sprint4/tests/mutation/mutate_check.py` |
| Formas de onda | Questa + `.do` | Traza del testbench del docente y del sistema, con colores y cursores | `sprint4/tests/sv/wave_rv32i_cpu.do`, `wave_system_top.do` |
| Lint | Verilator `--lint-only -Wall` | Todo el RTL del sistema, sin advertencias | `make -C sprint4/tests/cocotb lint` |

Resultados detallados en `sprint4/docs/results.md`.

---

## 14. Referencias

- Patterson & Hennessy, *Computer Organization and Design: RISC-V Edition*, 2nd ed., 2020.
- Harris & Harris, *Digital Design and Computer Architecture: RISC-V Edition*, 2022.
- RISC-V International, *The RISC-V Instruction Set Manual, Volume I: Unprivileged ISA*.
- Intel, *Clock Control Block (ALTCLKCTRL) IP Core User Guide*.
