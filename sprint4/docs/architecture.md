# Arquitectura — Proyecto Final: Microcontrolador RV32I

CE 3201 — Taller de Diseño Digital · Tarjeta DE10-Standard · Reloj base 50 MHz

**Equipo:** Isaac Arias, Josue Perez
**Profesores:** K. Calderón, R. García

---

## 1. Diagrama de bloques general

```text
 Host PC (Python)                                  FPGA (DE10-Standard)
┌───────────────┐   USB    ┌──────────┐   ┌──────────────────────────────────────────┐
│ jtag_fpga.py  │◄────────►│ jtag_    │◄──┤ vjtag_interface (tck)                    │
│ (cliente)     │  TCP     │ server   │   │      │  IR / DR / jtag_write_toggle      │
└───────────────┘  2540    │ .tcl     │   │      ▼                                   │
                           └──────────┘   │ vjtag_bus_bridge (tck ⇄ CLOCK_50)       │
                                          │      │  cola 1 + estado 0xFFFFFFF0       │
                                          │      ▼                                   │
                                          | bus_arbiter ◄── rv32i_cpu (fetch + datos)│
                                          │      │  prioridad: vJTAG > datos > fetch │
                                          │      │  + bus_mgr_id                     │
                                          │      ▼                                   │
                                          │ mmio_router (decodif. + permisos RAZ/WI) │
                                          │  ├─ ram_m10k (instr.)   0x00000–0x01FFF  │
                                          │  ├─ ram_m10k (entrada)  0x10000–0x1FFFF  │
                                          │  ├─ ram_m10k (salida)   0x20000–0x2FFFF  │
                                          │  ├─ ram_m10k (histog.)  0x30000–0x303FC  │
                                          │  ├─ led_hex_driver      0x40000 / 0x40004│
                                          │  └─ control_regs        0x50000–0x5000C  │
                                          │        └─ hw_timer (cuenta con busy)     │
                                          └──────────────────────────────────────────┘
```

Relojes: `tck` (vJTAG, generado por el IP) y `CLOCK_50` (50 MHz). El único cruce de dominio es el puente.

---

## 2. Managers y subordinates

| Rol | Bloque | Prioridad | Descripción |
|-----|--------|-----------|-------------|
| Manager | vJTAG (vía `vjtag_bus_bridge`) | 1 (más alta) | Carga de firmware e imagen, lectura de resultados |
| Manager | `rv32i_cpu`: bus de datos | 2 | `lw` / `sw` |
| Manager | `rv32i_cpu`: bus de instrucciones | 3 | Fetch (solo lectura) |
| Subordinate | `ram_m10k` (instrucciones) | — | Programa (2048 instrucciones) |
| Subordinate | `ram_m10k` (imagen entrada) | — | 16384 palabras |
| Subordinate | `ram_m10k` (imagen salida) | — | 16384 palabras |
| Subordinate | `ram_m10k` (histograma) | — | 256 contadores de 32 bits |
| Subordinate | `led_hex_driver` | — | LEDR y HEX |
| Subordinate | `control_regs` | — | CTRL, STATUS, THRESHOLD |

Todos los subordinates usan el handshake `valid/ready`. Un manager mantiene `addr`, `wdata` y `we` estables mientras `ready = 0`.

---

## 3. Diagramas de bloques por módulo

`[N]` = ancho de la señal en bits.

### 3.1 `rv32i_cpu` (Top Level)

```text
                       ┌──────────────────────────────┐
            clk [1] ──►│                              │──► imem_valid [1]
          reset [1] ──►│                              │──► imem_addr [32]
                       │                              │
     imem_ready [1] ──►│                              │──► dmem_valid [1]
     imem_rdata [32] ─►│         rv32i_cpu            │──► dmem_addr [32]
                       │                              │──► dmem_we [1]
      dmem_ready [1] ─►│                              │──► dmem_wdata [32]
     dmem_rdata [32] ─►│                              │
                       │                              │──► illegal_instruction [1]
                       └──────────────────────────────┘
```

### 3.2 `control_unit` (FSM multiciclo)

```text
                       ┌──────────────────────────────┐
            clk [1] ──►│                              │──► ctrl [struct]
          rst_n [1] ──►│                              │──► current_state [4]
                       │                              │
         opcode [7] ──►│                              │
         funct3 [3] ──►│       control_unit           │
   funct7_bit5 [1] ───►│                              │
                       │                              │
       i_ready [1] ───►│                              │
       d_ready [1] ───►│                              │
                       └──────────────────────────────┘
```

**`ctrl_signals_t` (struct packed, 17 bits):**

| Campo | Ancho | Descripción |
|-------|-------|-------------|
| `pc_write` | 1 | Habilita actualización del PC |
| `ir_write` | 1 | Habilita carga del IR |
| `pc_src` | 2 | Fuente del PC |
| `reg_write` | 1 | Habilita escritura al regfile |
| `wb_src` | 2 | Writeback |
| `alu_src_a` | 2 | Mux A |
| `alu_src_b` | 2 | Mux B |
| `alu_op` | 4 | Operación de la ALU |
| `mem_read` | 1 | Lectura de memoria |
| `mem_write` | 1 | Escritura de memoria |

### 3.3 `datapath`

```text
                       ┌──────────────────────────────┐
            clk [1] ──►│                              │──► imem_addr [32]
          rst_n [1] ──►│                              │
                       │                              │──► dmem_addr [32]
      ctrl [struct] ──►│                              │──► dmem_wdata [32]
   current_state [4] ─►│                              │──► dmem_we [1]
                       │            datapath          │
     imem_ready [1] ──►│                              │──► opcode [7]
     imem_rdata [32] ─►│                              │──► funct3 [3]
                       │                              │──► funct7_bit5 [1]
      dmem_ready [1] ─►│                              │──► zero [1]
     dmem_rdata [32] ─►│                              │──► illegal_opcode [1]
                       └──────────────────────────────┘
```

### 3.4 `alu` (adaptada del Sprint 1)

```text
                       ┌──────────────────────────────┐
        src_a [32] ───►│                              │──► result [32]
        src_b [32] ───►│            alu               │──► flags [4]
            op [4] ───►│          WIDTH=32            │      {Z, N, C, V}
                       └──────────────────────────────┘
```

### 3.5 `regfile_32` (reutilizado del Sprint 3)

```text
                       ┌──────────────────────────────┐
            clk [1] ──►│                              │──► mmio_ready [1]
          rst_n [1] ──►│                              │──► mmio_rdata [32]
                       │                              │
     mmio_addr [7] ───►│                              │──► rs1_data [32]
    mmio_wdata [32] ──►│                              │──► rs2_data [32]
        mmio_we [1] ──►│                              │
     mmio_valid [1] ──►│       regfile_32             │
                       │       DATA_W=32              │
      fsm_waddr [5] ──►│                              │
     fsm_wdata [32] ──►│                              │
         fsm_we [1] ──►│                              │
                       │                              │
        rs1_idx [5] ──►│                              │
        rs2_idx [5] ──►│                              │
                       └──────────────────────────────┘
```

### 3.6 `register_nb` (se instancia 31 veces dentro de `regfile_32`)

```text
                       ┌──────────────────────────────┐
            clk [1] ──►│                              │──► q [32]
          rst_n [1] ──►│                              │
                       │       register_nb            │
             we [1] ──►│         WIDTH=32             │
              d [32] ─►│                              │
                       └──────────────────────────────┘
```

### 3.7 `hw_timer` (reutilizado del Sprint 3)

```text
                       ┌──────────────────────────────┐
            clk [1] ──►│                              │──► count [32]
          rst_n [1] ──►│                              │──► timeout [1]
                       │                              │
          start [1] ──►│          hw_timer            │
     soft_reset [1] ──►│          WIDTH=32            │
           busy [1] ──►│                              │
    timer_limit [32] ─►│                              │
                       └──────────────────────────────┘
```

### 3.8 `bus_arbiter`

```text
                       ┌──────────────────────────────┐
            clk [1] ──►│                              │──► vjtag_ready [1]
          rst_n [1] ──►│                              │──► vjtag_rdata [32]
                       │                              │
     vjtag_addr [32] ─►│                              │──► data_ready [1]
    vjtag_wdata [32] ─►│                              │──► data_rdata [32]
        vjtag_we [1] ─►│                              │
     vjtag_valid [1] ─►│                              │──► fetch_ready [1]
                       │         bus_arbiter          │──► fetch_rdata [32]
      data_addr [32] ─►│                              │
     data_wdata [32] ─►│                              │──► bus_addr [32]
         data_we [1] ─►│                              │──► bus_wdata [32]
      data_valid [1] ─►│                              │──► bus_we [1]
                       │                              │──► bus_valid [1]
     fetch_addr [32] ─►│                              │──► bus_mgr_id [2]
     fetch_valid [1] ─►│                              │
                       │                              │
       bus_ready [1] ─►│                              │
      bus_rdata [32] ─►│                              │
                       └──────────────────────────────┘
```

### 3.9 `mmio_router`

```text
                       ┌──────────────────────────────┐
      mgr_addr [32] ──►│                              │──► mgr_ready [1]
         mgr_we [1] ──►│                              │──► mgr_rdata [32]
      mgr_valid [1] ──►│                              │
      mgr_id [2] ─────►│                              │──► imem_valid [1]
         cpu_run [1] ─►│         mmio_router          │──► img_in_valid [1]
                       │                              │──► img_out_valid [1]
  <sub>_ready [1] ×7 ─►│                              │──► hist_valid [1]
 <sub>_rdata [32] ×7 ─►│                              │──► ledr_valid [1]
                       │                              │──► hex_valid [1]
                       │                              │──► ctrl_valid [1]
                       └──────────────────────────────┘
  <sub> = imem, img_in, img_out, hist, ledr, hex, ctrl
```
### 3.10 `ram_m10k`

```text
                       ┌──────────────────────────────┐
            clk [1] ──►│                              │──► ready [1]
          rst_n [1] ──►│          ram_m10k            │──► rdata [32]
   addr [log2 DEPTH] ─►│   DEPTH, INIT_FILE           │
        wdata [32] ───►│                              │
            we [1] ───►│                              │
         valid [1] ───►│                              │
                       └──────────────────────────────┘
```
---

## 4. Convención de registros x0–x31

| Registro | Uso propuesto en el firmware | Justificación |
|----------|------------------------------|---------------|
| x0 | Cero cableado | Escrituras ignoradas (AC 1). |
| x1 | `ra` — return address | Requerido por pseudoinstrucciones `ret`/`jal`. |
| x2 | `sp` — stack pointer | Para rutinas de histograma. |
| x3 | Base RAM imagen entrada = `0x10000` | Cargado con `lui + addi` al inicio. |
| x4 | Base RAM imagen salida = `0x20000` | Análogo a x3. |
| x5 | Base RAM histograma = `0x30000` | Análogo a x3. |
| x6 | Puntero temporal (recorrido de imagen) | `lw x9, 0(x6)`. |
| x7 | Puntero temporal (histograma) | `lw x13, 0(x7)`, `sw x13, 0(x7)`. |
| x8 | Índice de píxel (0..16383) | Contador del bucle principal. |
| x9 | Valor del píxel actual | Leído desde RAM de imagen. |
| x10 | Umbral `TH` | Leído de THRESHOLD (0x5000C). |
| x11 | Constante 255 (blanco) | Para binarización. |
| x12 | Constante 0 (negro) | Para binarización. |
| x13 | Contador del histograma | Incremento de una "casilla". |
| x14 | Dirección temporal en histograma | `x5 + (x9 << 2)`. |
| x15–x31 | Libres | Reservados para futuras extensiones. |

Justificación: los registros `s*` (x8–x9) sobreviven a iteraciones del bucle; `t*` (x6–x7, x13–x14) son temporales; `a*` (x10–x12) son constantes del algoritmo.

---

## 5. Mapa de memoria (MMIO)

| Rango | Destino | Host | CPU | Tamaño |
|-------|---------|------|-----|--------|
| 0x00000–0x01FFF | RAM Instrucciones | R/W | RO (WI) | 8 KB (2048 instr.) |
| 0x10000–0x1FFFF | RAM Imagen Entrada | R/W | RO (WI) | 64 KB (16384 palabras) |
| 0x20000–0x2FFFF | RAM Imagen Salida | RO | R/W | 64 KB (16384 palabras) |
| 0x30000–0x303FC | RAM Histograma | RO | R/W | 1 KB (256 contadores) |
| 0x40000 | LEDR | R/W | R/W | 10 bits |
| 0x40004 | HEX | R/W | R/W | 24 bits |
| 0x50000 | CTRL | R/W | RO | bit 0: start |
| 0x50004 | STATUS | RO | R/W | bit 0: busy, bit 1: done |
| 0x5000C | THRESHOLD | R/W | RO | 32 bits (0-255 útil) |
| Otros | — | RAZ/WI | RAZ/WI | — |

**Protección:**
- **RO (WI):** escritura del CPU se descarta silenciosamente, `ready=1`.
- **RAZ:** lectura a dirección no mapeada devuelve 0, `ready=1`.

### 5.1 Implementación de los permisos (`mmio_router`)

El router recibe `bus_mgr_id` desde el árbitro y `cpu_run` desde `control_regs`. Las lecturas se permiten siempre; las escrituras solo si `wr_allowed = 1`:

| Región | Condición de escritura |
|---|---|
| Instrucciones | `mgr_id = VJTAG` **y** `cpu_run = 0` |
| Imagen entrada | `mgr_id = VJTAG` |
| Imagen salida, histograma | `mgr_id = DATA` |
| LEDR, HEX | `VJTAG` o `DATA` |
| CTRL, THRESHOLD | `VJTAG` |
| STATUS | `DATA` |

Además, el bus de fetch solo puede acceder a la RAM de instrucciones: cualquier otra dirección se trata como no mapeada y devuelve 0, que el CPU decodifica como instrucción ilegal.

**Write-Ignored sin bloqueo:** ante una escritura no permitida, el router no activa el `valid` del subordinado (la memoria no se modifica, porque todos los subordinados escriben solo con `valid && we`) y responde `ready = 1`, así el manager completa la transacción y continúa. El mismo mecanismo resuelve RAZ/WI para las direcciones no mapeadas.

**Regla de datos:** `rdata` solo es válido en lecturas, en el ciclo con `ready = 1`. En escrituras su valor no está definido.

### 5.2 Presupuesto de memoria

| Instancia | DEPTH | Bits de índice | M10K aprox. |
|---|---|---|---|
| Instrucciones | 2048 | 11 | 8 |
| Imagen entrada | 16384 | 14 | 64 |
| Imagen salida | 16384 | 14 | 64 |
| Histograma | 256 | 8 | 1 |
| **Total** | | | **≈137 de 557** |

Las cuatro son instancias del mismo módulo `ram_m10k`. El conteo real se confirma en el `.fit.rpt` (ver `evidencia_atributos.md`).

---

## 6. Topología del bus y árbitro

Bus compartido con tres managers y siete subordinates. El árbitro elige un manager por ciclo; el router decodifica la dirección y aplica los permisos.

### 6.1 Prioridad fija

`vJTAG > datos > fetch`

- **vJTAG contra CPU** es la única colisión real: ocurre cuando el host consulta STATUS mientras corre el firmware. El host tiene prioridad.
- **Datos contra fetch no colisionan** en un multiciclo: la CU solo activa `imem_valid` en FETCH y `dmem_valid` en MEM_READ/MEM_WRITE. Su orden se define igual para que el hardware tenga un comportamiento especificado en toda combinación de entradas; se eligió datos primero para terminar la instrucción en curso antes de traer la siguiente.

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

`ready` se entrega solo al manager con grant; los demás ven `ready = 0` y se congelan manteniendo `addr`, `wdata` y `we` (AC3). `rdata` se difunde a todos porque solo lo consume quien recibe `ready = 1`. El bus de fetch no tiene `we` ni `wdata`: no puede escribir por construcción.

## 7. FSM de control (`control_unit`)

Estados: `FETCH → DECODE → {MEM_ADR, EXECUTE, BRANCH, JUMP, LUI}`, con retorno a `FETCH`. Los estados de memoria (`MEM_READ`, `MEM_WRITE`) tienen stall si `d_ready = 0`. `FETCH` tiene stall si `i_ready = 0`.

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
| FETCH | PC en `imem_addr`; espera `i_ready` | `ir_write=1` si `i_ready`; `alu_op=ADD`, `pc_src=PC+4` |
| DECODE | Decodifica `opcode`/`funct3`/`funct7` | `alu_src_a=PC`, `alu_src_b=Imm` |
| MEM_ADR | Calcula `rs1 + imm` para `lw`/`sw` | `alu_src_a=rs1`, `alu_src_b=Imm`, `alu_op=ADD` |
| MEM_READ | Espera `d_ready` (stall) | `mem_read=1` |
| MEM_WB | Escribe `dmem_rdata` en `rd` | `reg_write=1`, `wb_src=Mem`, `pc_write=1` |
| MEM_WRITE | Espera `d_ready`; aplica `dmem_we=1` | `mem_write=1`, `pc_write=d_ready` |
| EXECUTE | Configura ALU según `funct3`/`funct7_bit5` | `alu_src_a=rs1`, `alu_src_b=rs2/Imm` |
| ALU_WB | Escribe `alu_result` en `rd`; reconfigura ALU | `reg_write=1`, `wb_src=ALU`, `pc_write=1` |
| BRANCH | Configura ALU (SUB/SLT) y `pc_write=1`; el datapath decide `branch_taken` | `alu_op` variable |
| JUMP | `JAL` → `PC+imm_J`; `JALR` → `(rs1+imm_I)&~1` | `reg_write=1`, `wb_src=PC+4` |
| LUI | Escribe `imm_U` en `rd` | `reg_write=1`, `wb_src=Imm` |

**Anti-loop combinacional:** la decisión `branch_taken` se calcula en el **datapath** usando `zero` + `funct3`, no en la CU. Rompe el ciclo `ctrl → ALU → zero → ctrl` que Verilator detecta como `UNOPTFLAT`.

```systemverilog
// datapath.sv
always_comb begin
    unique case (funct3)
        3'b000: branch_taken =  zero;   // BEQ
        3'b001: branch_taken = ~zero;   // BNE
        3'b100: branch_taken = ~zero;   // BLT
        3'b101: branch_taken =  zero;   // BGE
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
rv32i_cpu.sv (top)
├── control_unit.sv
│   └── cpu_pkg.sv            (state_t, ctrl_signals_t)
├── datapath.sv
│   ├── regfile_32.sv         (reutilizado Sprint 3)
│   │   └── register_nb.sv × 31
│   ├── alu.sv                (adaptado Sprint 1)
│   │   └── alu_types_pkg.sv
│   └── Instruction Register, PC, Muxes, Branch Logic
│
└── Integración del sistema (top_level)
    ├── bus_pkg.sv            (mgr_id_t, compartido por árbitro y router)
    ├── bus_arbiter.sv        (adaptado Sprint 3: 3 managers + lock)
    ├── mmio_router.sv        (adaptado Sprint 3: Tabla 2 + permisos)
    ├── ram_m10k.sv × 4       (instrucciones, entrada, salida, histograma)
    ├── control_regs.sv       (adaptado Sprint 3: cpu_run, done)
    ├── led_hex_driver.sv     (reutilizado Sprint 3)
    ├── vjtag_interface.sv    (reutilizado Sprint 3)
    └── vjtag_bus_bridge.sv   (reutilizado Sprint 3)
```

---

## 10. Decisiones de diseño

| Tema | Decisión | Motivo |
|------|----------|--------|
| Arquitectura | Multiciclo Harvard | Menor complejidad, menos área y sin hazards de pipeline. Cumple AC 3. |
| Píxel | 1 palabra de 32 bits | Elimina byte-enable y shifts. Cabe en los M10K (256 KB total). |
| `x0` | Cableado a 0 en hardware | Estándar RISC-V. Simplifica writeback. |
| `funct7_bit5` | Puerto dedicado en la CU | Distingue ADD/SUB y SRL/SRA. |
| Branch | Decisión en el datapath, no en la CU | Rompe el loop combinacional `ctrl ↔ zero`. Ver §6. |
| `dmem_we` | Forzado en `MEM_WRITE` desde el datapath | Cumple protocolo valid/ready bajo latencia de memoria. |
| `illegal_instruction` | Registrado en el top (pulso de 1 ciclo) | `test_rv32i.illegal` PASS. |
| ALU | Reconfigurada en `ALU_WB` (no solo en EXECUTE) | Mantiene `alu_result` estable al escribir en `rd`. |
| Bus | Un solo bus compartido con árbitro de 3 managers | Reutiliza la infraestructura del Sprint 3; fetch y datos nunca colisionan en multiciclo. |
| Permisos | Aplicados en el router según `bus_mgr_id` | La matriz de la Tabla 2 queda en un solo bloque; las memorias no conocen el mapa. |
| Memorias | Un módulo `ram_m10k` parametrizable ×4 | Un solo diseño verificado; índice de palabra como puerto. |
---

## 11. Verificación

| Nivel | Herramienta | Cobertura | Evidencia |
|-------|-------------|-----------|-----------|
| ALU aislada | Cocotb + Icarus | 10 operaciones + flags | `sprint4/tests/cocotb/alu/` |
| Control Unit aislada | Cocotb + Icarus | 5 tests (stall, R-Type, lw, sw) | `sprint4/tests/cocotb/control_unit/` |
| Integración CPU | Cocotb + Icarus | 2 tests (smoke + stall) | `sprint4/tests/cocotb/rv32i_cpu/` |
| 28 instrucciones (oficial) | Cocotb + Verilator | **29/29 PASS** | `sprint4/tests/rv32i_prof/` |
| `mmio_router` | Cocotb + Verilator | Decodificación, permisos, RAZ/WI, stall (3 tests) | `sprint4/tests/cocotb/mmio_router/` |
| `bus_arbiter` | Cocotb + Verilator | Prioridad, lock bajo stall, fetch sin escritura (9 tests) | `sprint4/tests/cocotb/bus_arbiter/` |
| `ram_m10k` | Cocotb + Verilator | Latencia, INIT_FILE, WI sin valid (6 tests) | `sprint4/tests/cocotb/ram_m10k/` |

Resultados detallados en `sprint4/docs/results.md`.

---

## 12. Referencias

- Patterson & Hennessy, *Computer Organization and Design: RISC-V Edition*, 2nd ed., 2020.
- Harris & Harris, *Digital Design and Computer Architecture: RISC-V Edition*, 2022.
- RISC-V International, *The RISC-V Instruction Set Manual, Volume I: Unprivileged ISA*.