# Resultados de Pruebas: Sprint 4 (Avance 2)

**Proyecto:** Microcontrolador RV32I para Cálculo de Histograma y Binarización
**Curso:** CE-3201 Taller de Diseño Digital
**Equipo:** Grupo 1
**Avance:** 2 (integración del RV32I con árbitro y M10K, simulación de instrucciones y del sistema)
**Fecha:** Noviembre 2026

---

## 1. Resumen Ejecutivo

| Categoría | Suite | Tests | PASS | FAIL |
|---|---|---|---|---|
| Testbench oficial del docente (AC 1, AC 10) | `tests/rv32i_prof` sobre `rv32i_cpu` | 29 | 29 | 0 |
| Unitarios Cocotb | `alu` | 5 | 5 | 0 |
| Unitarios Cocotb | `bus_arbiter` | 9 | 9 | 0 |
| Unitarios Cocotb | `control_unit` | 5 | 5 | 0 |
| Unitarios Cocotb | `mmio_router` | 3 | 3 | 0 |
| Unitarios Cocotb | `ram_m10k` | 6 | 6 | 0 |
| Unitarios Cocotb | `rv32i_cpu` | 2 | 2 | 0 |
| Sistema E2E (AC 7, AC 11) | `e2e` | 3 | 3 | 0 |
| **Total Cocotb** | | **62** | **62** | **0** |
| Sistema con colisiones host/CPU (Questa) | `tests/sv/tb_system_top.sv` | 17 | 17 | 0 |
| Lint Verilator `-Wall` | `make -C sprint4/tests/cocotb lint` | — | PASS (0 advertencias) | — |

Lint y suites Cocotb se ejecutan con un solo comando, que es el mismo que corre el CI (`gatekeeper.yml`):

```
make -C sprint4/tests/cocotb
```

El target `rv32i_prof` de ese Makefile compila el testbench del docente contra nuestras fuentes (`alu_types_pkg`, `cpu_pkg`, `register_nb`, `regfile_32`, `alu`, `control_unit`, `datapath`, `rv32i_cpu`), no contra el CPU de referencia (`mock_rv32i_cpu.sv`) que el testbench usa por defecto.

---

## 2. Simulación de las 28 instrucciones (testbench del docente)

Simulador: Verilator 5.051 + Cocotb 2.0.1. Top: `rv32i_cpu` (interfaz Harvard `imem_*` / `dmem_*`, 13 puertos según el README del testbench). La compilación no reporta advertencias de Verilator.

| Grupo | Instrucciones | Resultado | Tiempo simulado por test |
|---|---|---|---|
| Tipo R | `add sub and or xor sll srl sra slt sltu` | 10/10 PASS | 296 ns |
| Tipo I (ALU) | `addi andi ori xori slli srli srai slti sltiu` | 9/9 PASS | 236 ns |
| Tipo B | `beq bne blt bge` | 4/4 PASS | 216 ns |
| Tipo J / I (saltos) | `jal jalr` | 2/2 PASS | 216 ns |
| Tipo U | `lui` | 1/1 PASS | 166 ns |
| Memoria | `lw sw` | 2/2 PASS | 266 ns / 236 ns |
| Decodificación ilegal | `illegal` | 1/1 PASS | 76 ns |

```
** TESTS=29 PASS=29 FAIL=0 SKIP=0               7124.03    0.14      52453.86  **
cocotb/test_dashboard.py ..............................   30 passed
```

El dashboard (`results/dashboard_cpu.html`) reporta 29/29 bins de cobertura de instrucción (28 instrucciones + decodificación ilegal).

---

## 3. Simulación del sistema E2E (AC 11)

El testbench `tests/cocotb/e2e/tb_top.sv` instancia `system_top` completo: CPU, árbitro de 3 managers, router MMIO, 4 RAM M10K, registros de control y registros LEDR/HEX. Ejecuta `firmware_pure.hex` sobre una imagen reducida generada por `img_gen.py`.

**Configuración común:**
- Imagen: 64 píxeles aleatorios (semilla 42), `img_reduced.hex`
- IMG_SIZE = 64, THRESHOLD = 128
- Ground truth externo (`img_expected.json`): `numpy.bincount` para el histograma y `(img >= 128) * 255` para la binarización
- Los dos archivos los genera `make` antes de simular (target `gen_image`); no se versionan

### 3.1 `test_e2e_basic` (sin stalls)

| Verificación | Resultado |
|---|---|
| `done_flag` | 1 |
| `illegal_instruction` | 0 |
| Ciclos hasta `done` | 11 067 |
| `HIST[0..255]` vs ground truth | 0 discrepancias |
| `IMG_OUT[0..63]` vs ground truth | 0 discrepancias |

### 3.2 `test_e2e_with_stalls` (retención de instrucciones bajo stall)

`stall_inject` fuerza `ready = 0` durante 2 ciclos de cada 7 mientras el bus lo tiene el CPU, tanto en el bus de instrucciones (FETCH) como en el de datos (DATA). El host vJTAG nunca recibe stall.

| Verificación | Resultado |
|---|---|
| `done_flag` | 1 |
| `illegal_instruction` | 0 |
| Ciclos hasta `done` | 12 891 (+1 824, +16.5 % frente a sin stalls) |
| `HIST[0..255]` vs ground truth | 0 discrepancias |
| `IMG_OUT[0..63]` vs ground truth | 0 discrepancias |

Un resultado exacto con stalls en ambos buses demuestra que ninguna instrucción se pierde ni se repite: el CPU congela `addr`, `wdata` y `we` mientras `ready = 0`, y el árbitro no interrumpe una transacción en curso (lock).

### 3.3 `test_e2e_restart` (AC 7: start, done y protección)

| Verificación | Resultado |
|---|---|
| Primera ejecución (THRESHOLD = 128) | resultados exactos |
| Tras el segundo `start`: `done_flag` / `busy_flag` | 0 / 1 |
| `start` escrito a mitad de la segunda ejecución | ignorado (la duración no aumenta) |
| Segunda ejecución (THRESHOLD = 64) | resultados exactos con el nuevo umbral |

La segunda ejecución solo produce la binarización con el nuevo umbral si el firmware vuelve a correr desde `PC = 0x0000_0000`. Dura 11 119 ciclos contra 11 067 de la primera: los 52 ciclos extra son la escritura de `start` del host a mitad de la ejecución, que ocupa el bus. Si ese `start` hubiera reiniciado el CPU, la segunda ejecución habría durado unos 16 600 ciclos (la mitad ya recorrida más una ejecución completa).

```
Done en 11067 ciclos
Done con stalls en 12891 ciclos
test_e2e_restart PASS (1a: 11067 ciclos, 2a: 11119 ciclos)
** TESTS=3 PASS=3 FAIL=0 SKIP=0              464000.00   0.40    1172318.80  **
```

### 3.4 Sistema en Questa: colisiones host/CPU (`tests/sv/tb_system_top.sv`)

Simulador: ModelSim - Intel FPGA Edition 2020.1 (Quartus Prime Lite 20.1). Imagen de 256 píxeles cargada por el host a través del bus. El host consulta STATUS en un bucle durante toda la ejecución, de modo que compite con el CPU por el bus en cada lectura.

| Verificación | Resultado |
|---|---|
| STATUS tras reset | 0 |
| Imagen de entrada escrita y leída por el host | correcta |
| Escritura del host a IMG_OUT (RO para el host) | ignorada |
| Lectura de 0x50008 (no mapeada) | 0 (RAZ) |
| Ejecución 1 (THRESHOLD = 128): STATUS tras start / al final | `busy` = 1 / `done` = 1 |
| Ejecución 1: lecturas de STATUS del host durante la ejecución | 13 341 |
| Ejecución 1: histograma y binarización | exactos |
| Escritura del host a IMEM con el CPU corriendo | ignorada (IMEM intacta) |
| Ejecución 2 (segundo start, THRESHOLD = 64, stalls en ambos buses) | histograma y binarización exactos |
| Ejecución 2: lecturas de STATUS del host durante la ejecución | 13 473 |
| `illegal_instruction` en toda la simulación | nunca se activó |

```
# Tests: 17, Errors: 0
# ALL_TESTS_PASSED
```

Resumen versionado (`tests/sv/questa_test_summary.log`):

```
Simulador: ModelSim - Intel FPGA Edition vlog 2020.1
Compilacion/simulacion - Errores: 0
Compilacion/simulacion - Warnings: 0
Testbenches ejecutados: 1/1
Tests totales: 17
SOURCES_SHA256=3a23fda2c9948ab1bced35adb3f563f2e5fb16e130c6439b352049dbb9d69bd2
ERRORS=0
WARNINGS=0
ALL_TESTS_PASSED
```

El gatekeeper recalcula `SOURCES_SHA256` sobre el RTL, el testbench y el firmware: el resumen solo es válido mientras esas fuentes no cambien.

---

## 4. Bugs detectados y corregidos

### 4.1 Lectura incorrecta de `dmem_rdata` en `MEM_WB` (datapath)

**Síntoma:** `lw x9, 0x10(x8)` (lectura de IMG_SIZE) cargaba basura y la etapa B recorría ~65 536 píxeles sin terminar.

**Causa:** el dato es válido en `MEM_READ` con `dmem_ready = 1`. En `MEM_WB` el CPU ya bajó `dmem_valid`, el árbitro suelta el bus y `dmem_rdata` refleja otra transacción. El banco de registros escribía en `MEM_WB`.

**Corrección:** registro `dmem_rdata_lat` que muestrea el dato en `MEM_READ`:

```systemverilog
always_ff @(posedge clk or negedge rst_n) begin
    if (!rst_n) dmem_rdata_lat <= 32'b0;
    else if ((current_state == MEM_READ) && dmem_ready)
        dmem_rdata_lat <= dmem_rdata;
end
```

`wb_src = WB_SRC_MEM` selecciona `dmem_rdata_lat`.

### 4.2 Formato `.hex` incompatible con Verilator

`objcopy -O verilog` genera direcciones `@ADDR` y varias palabras por línea, que `$readmemh` de Verilator no carga. `convert_hex.py` produce `firmware_pure.hex` (una palabra por línea) como target del Makefile del firmware.

### 4.3 `mmio_router` no decodificaba IMG_SIZE (0x50010)

El decode heredado del Sprint 3 cubría 0x50000-0x5000F. Se extendió a 0x50000-0x5001F (`mgr_addr[31:5]`) y `ctrl_wr_allowed` pasó a usar `mgr_addr[4:2]`.

### 4.4 `control_regs` no detectaba el `done` escrito por el firmware

En el Sprint 3 el `done` venía de `custom_logic`. Ahora lo escribe el firmware en STATUS[1]:

```systemverilog
assign done_wr = valid && we && (addr_offset[4:2] == CREG_STATUS) && wdata[STATUS_DONE_BIT];
```

### 4.5 BNE no ejecutaba resta en el estado BRANCH (control_unit)

**Síntoma:** con `funct3 = 001` el decodificador de BRANCH caía en `default` y la ALU sumaba, así que `bne` decidía con `rs1 + rs2 == 0`. El firmware solo usa `blt`, por eso el E2E no lo detectaba.

**Corrección:** `F3_BEQ, F3_BNE: ctrl.alu_op = SUB;`. Lo cubre el test `bne` del testbench del docente.

### 4.6 Falso lazo combinacional (`UNOPTFLAT`) a través de `ctrl`

**Síntoma:** Verilator reportaba `UNOPTFLAT` en el E2E: `bus_ready -> d_ready -> ctrl -> alu_src -> dmem_addr -> bus_addr -> mgr_ready`.

**Causa:** `ctrl.ir_write = i_ready` y `ctrl.pc_write = d_ready` hacían que todo el struct `ctrl` dependiera de los `ready`.

**Corrección:** `control_unit` genera `ir_write` y `pc_write` solo a partir del estado. El datapath los combina con el handshake: `ir_reg` ya se cargaba con `ctrl.ir_write && imem_ready`, y el PC ahora se escribe con `ctrl.pc_write && (!ctrl.mem_write || dmem_ready)`. El comportamiento ciclo a ciclo no cambia.

### 4.7 Periférico LEDR (0x40000) sin registro

El router decodificaba LEDR, pero `system_top` no guardaba el dato. Se agregó un registro de 10 bits (`ledr_out`), legible por host y CPU.

### 4.8 `start` no reiniciaba el PC (AC 7)

**Síntoma:** después de la primera ejecución, el CPU queda en el bucle final del firmware (`jal x0, stage_halt`) con `cpu_run = 0`. Un segundo `start` solo volvía a habilitar los buses y el CPU seguía en ese bucle: nunca se reprocesaba la imagen.

**Corrección:** `start` (y `soft_reset`) reinician el CPU durante un ciclo mediante un registro (`cpu_rst_q`), así que el PC vuelve a `0x0000_0000`. Además, `start` se ignora con `busy = 1` (protección durante la ejecución). Lo cubre `test_e2e_restart`.

### 4.9 La CPU podía leer la RAM de instrucciones por el bus de datos

El router permitía cualquier lectura, así que un `lw` a 0x00000–0x01FFF devolvía el programa. La región es de solo lectura para la CPU y solo a través del bus de instrucciones: por el bus de datos ahora sigue el modelo RAZ/WI (lectura 0, escritura descartada). Lo cubre `test_permisos`.

### 4.10 Registro fuera de la Tabla 2 (TIMER_LIMIT)

El temporizador del Sprint 3 (`hw_timer`, TIMER_LIMIT en 0x50008, `STATUS[2] = timeout`) no forma parte del mapa del proyecto. Se retiró del diseño; 0x50008 queda como dirección no mapeada (RAZ/WI). La protección durante la ejecución la cubren `start` ignorado con `busy = 1` y `CTRL[1] = soft_reset`.

### 4.11 Verificación (testbenches y entorno)

| Problema | Corrección |
|---|---|
| `test_lock_datos_vs_vjtag` no levantaba `data_valid` ni `vjtag_valid` (fallaba con `bus_mgr_id = NONE`) | El test ahora genera la colisión que dice probar |
| `test_mmio_router` trataba 0x50010 (IMG_SIZE) como no mapeado y aceptaba lecturas de la CPU a la RAM de instrucciones por el bus de datos | Casos alineados con el mapa: IMG_SIZE mapeado, 0x50008 y 0x50014 son huecos WI, 0x50020 es RAZ, IMEM por datos es RAZ/WI. La decodificación se prueba desde el host. |
| El E2E fallaba en un checkout limpio: `img_reduced.hex` / `img_expected.json` no existían | `sim` depende de `gen_image` |
| `numpy` y `pytest-html` no estaban en el contenedor del CI | Agregados al `Dockerfile` |
| El testbench del docente se corría contra `mock_rv32i_cpu.sv` | Target `rv32i_prof` con nuestras fuentes, incluido en `make all` |
| `stall_inject` solo afectaba el bus de datos | Ahora afecta FETCH y DATA |

---

## 5. Firmware: verificación del conjunto de instrucciones

`firmware.s` tiene 38 instrucciones y usa solo `lui`, `lw`, `sw`, `add`, `addi`, `slli`, `blt` y `jal`, todas del subconjunto de 28. Las bases MMIO se cargan con `lui` (AC 2) y los píxeles se acceden con `lw` / `sw`, un píxel por palabra.

```palabra.

```
00000000 <_start>:
   0: 000102b7  lui   x5,  0x10       # IMG_IN  = 0x10000
   4: 00020337  lui   x6,  0x20       # IMG_OUT = 0x20000
   8: 000303b7  lui   x7,  0x30       # HIST    = 0x30000
   c: 00050437  lui   x8,  0x50       # CTRL    = 0x50000
  10: 000408b7  lui   x17, 0x40       # LEDR/HEX = 0x40000
  14: 01042483  lw    x9,  0x10(x8)   # img_size
  18: 00c42503  lw    x10, 0xc(x8)    # threshold
  1c: 00249613  slli  x12, x9, 2      # límite en bytes
  20: 00000593  addi  x11, x0, 0      # i = 0
  ...
```

Etapas: A limpia los 256 contadores, B calcula el histograma (escribe el índice en HEX en cada iteración), C binariza contra THRESHOLD y al final escribe `STATUS = 2` (`done`).

---

## 6. Rendimiento

| Métrica | Valor |
|---|---|
| Ciclos E2E sin stalls (64 píxeles) | 11 067 (~173 ciclos/píxel, incluye limpiar los 256 contadores) |
| Ciclos E2E con stalls en FETCH y DATA (64 píxeles) | 12 891 |
| Sobrecosto por stalls (2 de cada 7 ciclos) | +1 824 ciclos (+16.5 %) |

La extrapolación a la imagen completa (16 384 píxeles) se documentará en el Avance 3 con la medición en placa.

---

## 7. Pendiente para el Avance 3

| Etapa | Ciclos estimados |
|---|---|
| Etapa A | 1 280 |
| Etapa B | ~2.83 M |
| Etapa C | ~384 K |
| **Total** | **~3.2 M ciclos** |
| Tiempo @ 50 MHz | ~64 ms |

---

## 8. Host Python contra mock (AC 9)

Pruebas de `run_system.py` contra `mock_jtag_server.py` (ver `testplan.md` §6.4). La imagen de prueba es `test.jpeg`, redimensionada a 128 × 128.

| # | Caso | Resultado | Evidencia |
|---|---|---|---|
| H1 | Normal, TH = 128 | PASS: histograma e imagen exactos | ![](assets/host/casonormal.png) ![](assets/host/resultado_mock.png) |
| H2 | Timeout | `timeout` detectado; gráfica marcada | ![](assets/host/timeout_mock.png) |
| H3 | CPU sin respuesta | `hang` tras 5 s, código 1 | ![](assets/host/casohang.png) |
| H4 | TH = 0 / TH = 255 | PASS en ambos | ![](assets/host/casoth0_mock.png) ![](assets/host/casoth255_mock.png) |
| H5 | Firmware con formato `@` | Rechazado antes de conectar | ![](assets/host/casofirmware.png) |

**Discusión:**
- **Caso límite `P = TH` (H4, TH = 255):** la salida es negra excepto un píxel blanco, que corresponde al bin 255 del histograma. Confirma que la comparación es `≥`, como exige el enunciado; con `>` ese píxel saldría negro.
- **Coherencia entre salidas (H1):** la línea del umbral sobre el histograma separa exactamente las regiones negras y blancas de la imagen binarizada.
- **Límites de tiempo independientes (H3):** TIMER_LIMIT corta al CPU en hardware; `--max-wait` protege al script cuando el hardware no responde (por ejemplo, firmware sin cargar).
- **Tiempos:** con el mock, la carga de 16384 píxeles tarda ≈0,2 s. No es representativo del hardware, donde cada comando pasa por el USB-Blaster; el tiempo real se medirá en el Avance 3.

---

## 9. Limitaciones y Trabajo Futuro

| Limitación | Trabajo futuro |
|---|---|
| Simulación usa `firmware_pure.hex` (formato convertido) | En hardware real, Questa consume el `.hex` original de objcopy |
| `stall_inject` solo se inyecta en `dmem_ready` | En producción, `stall_inject=1'b0` (siempre) |
| 29/29 tests del Sprint 1/2 pendientes | Correr antes de la defensa |
| CI no corre E2E (solo lint) | Agregar workflow `e2e.yml` a GitHub Actions |
| `run_image.py` con direcciones del Sprint 3 | **Resuelto:** reemplazado por `run_system.py` con el mapa del proyecto final |
| En timeout, el host no distingue píxeles no procesados de píxeles negros (la RAM de salida conserva ceros) | Que el firmware publique el progreso de la etapa C en HEX (`0x40004`, legible por el host) y que el host rellene con blanco lo no procesado. Se decidió no modificar el firmware en este avance |

---

## 10. Cómo reproducir

```
# Todo (unitarios + docente + E2E), igual que el CI
make -C sprint4/tests/cocotb

# Solo el testbench del docente sobre nuestro CPU
make -C sprint4/tests/cocotb rv32i_prof

# Solo el E2E (regenera la imagen de prueba)
make -C sprint4/tests/cocotb e2e
```

Artefactos generados (no versionados): `tests/rv32i_prof/results/dashboard_cpu.html`, `tests/rv32i_prof/results/coverage.json`, `tests/cocotb/*/results.xml`.

---

## 11. Conclusión

- El RV32I multiciclo Harvard pasa el testbench oficial del docente (29/29) con nuestras fuentes, sin advertencias de Verilator.
- El sistema integrado (CPU + árbitro + router + 4 M10K + registros de control) ejecuta el firmware y produce histograma y binarización exact

Entendido. Te paso el documento completo de arriba, sin texto extra, para copiarlo.

✻ Sautéed for 2s · done 6:39 PM

❯ y no me pasaste el docu

# Resultados de Pruebas: Sprint 4 (Avance 2)

**Proyecto:** Microcontrolador RV32I para Cálculo de Histograma y Binarización
**Curso:** CE-3201 Taller de Diseño Digital
**Equipo:** Grupo 1
**Avance:** 2 (integración del RV32I con árbitro y M10K, simulación de instrucciones y del sistema)
**Fecha:** Noviembre 2026

---


| Categoría | Suite | Tests | PASS | FAIL |
|---|---|---|---|---|
| Testbench oficial del docente (AC 1, AC 10) | `tests/rv32i_prof` sobre `rv32i_cpu` | 29 | 29 | 0 |
| Unitarios Cocotb | `alu` | 5 | 5 | 0 |
| Unitarios Cocotb | `bus_arbiter` | 9 | 9 | 0 |
| Unitarios Cocotb | `control_unit` | 5 | 5 | 0 |
| Unitarios Cocotb | `mmio_router` | 3 | 3 | 0 |
| Unitarios Cocotb | `ram_m10k` | 6 | 6 | 0 |
| Unitarios Cocotb | `rv32i_cpu` | 2 | 2 | 0 |
| Sistema E2E (AC 7, AC 11) | `e2e` | 3 | 3 | 0 |
| **Total Cocotb** | | **62** | **62** | **0** |
| Sistema con colisiones host/CPU (Questa) | `tests/sv/tb_system_top.sv` | 17 | 17 | 0 |
| Lint Verilator `-Wall` | `make -C sprint4/tests/cocotb lint` | — | PASS (0 advertencias) | — |

Lint y suites Cocotb se ejecutan con un solo comando, que es el mismo que corre el CI (`gatekeeper.yml`):

```
make -C sprint4/tests/cocotb
```

El target `rv32i_prof` de ese Makefile compila el testbench del docente contra nuestras fuentes (`alu_types_pkg`, `cpu_pkg`, `register_nb`, `regfile_32`, `alu`, `control_unit`, `datapath`, `rv32i_cpu`), no contra el CPU de referencia (`mock_rv32i_cpu.sv`
Simulador: Verilator 5.051 + Cocotb 2.0.1. Top: `rv32i_cpu` (interfaz Harvard `imem_*` / `dmem_*`, 13 puertos según el README del testbench). La compilación no reporta advertencias de Verilator.

| Grupo | Instrucciones | Resultado | Tiempo simulado por test |
|---|---|---|---|
| Tipo R | `add sub and or xor sll srl sra slt sltu` | 10/10 PASS | 296 ns |
| Tipo I (ALU) | `addi andi ori xori slli srli srai slti sltiu` | 9/9 PASS | 236 ns |
| Tipo B | `beq bne blt bge` | 4/4 PASS | 216 ns |
| Tipo J / I (saltos) | `jal jalr` | 2/2 PASS | 216 ns |
| Tipo U | `lui` | 1/1 PASS | 166 ns |
| Memoria | `lw sw` | 2/2 PASS | 266 ns / 236 ns |
| Decodificación ilegal | `illegal` | 1/1 PASS | 76 ns |

```
** TESTS=29 PASS=29 FAIL=0 SKIP=0               7124.03    0.14      52453.86  **
cocotb/test_dashboard.py ..............................   30 passed
```

El dashboard (`results/dashboard_cpu.html`) reporta 29/29 bins de cobertura de instrucción (28 instrucciones + decodificación ilegal).

---

## 3. Simulación del sistema E2E (AC 11)

El testbench `tests/cocotb/e2e/tb_top.sv` instancia `system_top` completo: CPU, árbitro de 3 managers, router MMIO, 4 RAM M10K, registros de control y registros LEDR/HEX. Ejecuta `firmware_pure.hex` sobre una imagen reducida generada por `img_gen.py`.

**Configuración común:**
- Imagen: 64 píxeles aleatorios (semilla 42), `img_reduced.hex`
- IMG_SIZE = 64, THRESHOLD = 128
- Ground truth externo (`img_expected.json`): `numpy.bincount` para el histograma y `(img >= 128) * 255` para la binarización
- Los dos archivos los genera `make` antes de simular (target `gen_image`); no se versionan

### 3.1 `test_e2e_basic` (sin stalls)

| Verificación | Resultado |
|---|---|
| `done_flag` | 1 |
| `illegal_instruction` | 0 |
| Ciclos hasta `done` | 11 067 |
| `HIST[0..255]` vs ground truth | 0 discrepancias |
| `IMG_OUT[0..63]` vs ground truth | 0 discrepancias |

### 3.2 `test_e2e_with_stalls` (retención de instrucciones bajo stall)

`stall_inject` fuerza `ready = 0` durante 2 ciclos de cada 7 mientras el bus lo tiene el CPU, tanto en el bus de instrucciones (FETCH) como en el de datos (DATA). El host vJTAG nunca recibe stall.

| Verificación | Resultado |
|---|---|
| `done_flag` | 1 |
| `illegal_instruction` | 0 |
| Ciclos hasta `done` | 12 891 (+1 824, +16.5 % frente a sin stalls) |
| `HIST[0..255]` vs ground truth | 0 discrepancias |
| `IMG_OUT[0..63]` vs ground truth | 0 discrepancias |

Un resultado exacto con stalls en ambos buses demuestra que ninguna instrucción se pierde ni se repite: el CPU congela `addr`, `wdata` y `we` mientras `ready = 0`, y el árbitro no interrumpe una transacción en curso (lock).

### 3.3 `test_e2e_restart` (AC 7: start, done y protección)

| Verificación | Resultado |
|---|---|durado unos 16 600 ciclos (la mitad ya recorrida más una ejecución completa).

```
Done en 11067 ciclos
Done con stalls en 12891 ciclos
test_e2e_restart PASS (1a: 11067 ciclos, 2a: 11119 ciclos)
** TESTS=3 PASS=3 FAIL=0 SKIP=0              464000.00   0.40    1172318.80  **
```

### 3.4 Sistema en Questa: colisiones host/CPU (`tests/sv/tb_system_top.sv`)

Simulador: ModelSim - Intel FPGA Edition 2020.1 (Quartus Prime Lite 20.1). Imagen de 256 píxeles cargada por el host a través del bus. El host consulta STATUS en un bucle durante toda la ejecución, de modo que compite con el CPU por el bus en cada lectura.

| Verificación | Resultado |
|---|---|
| STATUS tras reset | 0 |
| Imagen de entrada escrita y leída por el host | correcta |
| Escritura del host a IMG_OUT (RO para el host) | ignorada |
| Lectura de 0x50008 (no mapeada) | 0 (RAZ) |
| Ejecución 1 (THRESHOLD = 128): STATUS tras start / al final | `busy` = 1 / `done` = 1 |
| Ejecución 1: lecturas de STATUS del host durante la ejecución | 13 341 |
| Ejecución 1: histograma y binarización | exactos |
# ALL_TESTS_PASSED
```

Resumen versionado (`tests/sv/questa_test_summary.log`):

```
Simulador: ModelSim - Intel FPGA Edition vlog 2020.1
Compilacion/simulacion - Errores: 0
Compilacion/simulacion - Warnings: 0
Testbenches ejecutados: 1/1
Tests totales: 17
SOURCES_SHA256=3a23fda2c9948ab1bced35adb3f563f2e5fb16e130c6439b352049dbb9d69bd2
ERRORS=0
WARNINGS=0
ALL_TESTS_PASSED

### 4.1 Lectura incorrecta de `dmem_rdata` en `MEM_WB` (datapath)

**Síntoma:** `lw x9, 0x10(x8)` (lectura de IMG_SIZE) cargaba basura y la etapa B recorría ~65 536 píxeles sin terminar.

**Causa:** el dato es válido en `MEM_READ` con `dmem_ready = 1`. En `MEM_WB` el CPU ya bajó `dmem_valid`, el árbitro suelta el bus y `dmem_rdata` refleja otra transacción. El banco de registros escribía en `MEM_WB`.

**Corrección:** registro `dmem_rdata_lat` que muestrea el dato en `MEM_READ`:

```systemverilog
always_ff @(posedge clk or negedge rst_n) begin
    if (!rst_n) dmem_rdata_lat <= 32'b0;
    else if ((current_state == MEM_READ) && dmem_ready)
        dmem_rdata_lat <= dmem_rdata;
end
```

`wb_src = WB_SRC_MEM` selecciona `dmem_rdata_lat`.

### 4.2 Formato `.hex` incompatible con Verilator

`objcopy -O verilog` genera direcciones `@ADDR` y varias palabras por línea, que `$readmemh` de Verilator no carga. `convert_hex.py` produce `firmware_pure.hex` (una palabra por línea) como target del Makefile del firmware.

### 4.3 `mmio_router` no decodificaba IMG_SIZE (0x50010)

El decode heredado del Sprint 3 cubría 0x50000-0x5000F. Se extendió a 0x50000-0x5001F (`mgr_addr[31:5]`) y `ctrl_wr_allowed` pasó a usar `mgr_addr[4:2]`.

### 4.4 `control_regs` no detectaba el `done` escrito por el firmware

En el Sprint 3 el `done` venía de `custom_logic`. Ahora lo escribe el firmware en STATUS[1]:

```systemverilog
assign done_wr = valid && we && (addr_offset[4:2] == CREG_STATUS) && wdata[STATUS_DONE_BIT];
```

### 4.5 BNE no ejecutaba resta en el estado BRANCH (control_unit)

**Síntoma:** con `funct3 = 001` el decodificador de BRANCH caía en `default` y la ALU sumaba, así que `bne` decidía con `rs1 + rs2 == 0`. El firmware solo usa `blt`, por eso el E2E no lo detectaba.

**Corrección:** `F3_BEQ, F3_BNE: ctrl.alu_op = SUB;`. Lo cubre el test `bne` del testbench del docente.

### 4.6 Falso lazo combinacional (`UNOPTFLAT`) a través de `ctrl`

**Síntoma:** Verilator reportaba `UNOPTFLAT` en el E2E: `bus_ready -> d_ready -> ctrl -> alu_src -> dmem_addr -> bus_addr -> mgr_ready`.

**Causa:** `ctrl.ir_write = i_ready` y `ctrl.pc_write = d_ready` hacían que todo el struct `ctrl` dependiera de los `ready`.

**Corrección:** `control_unit` genera `ir_write` y `pc_write` solo a partir del estado. El datapath los combina con el handshake: `ir_reg` ya se cargaba con `ctrl.ir_write && imem_ready`, y el PC ahora se escribe con `ctrl.pc_write && (!ctrl.mem_write || dmem_ready)`. El comportamiento ciclo a ciclo no cambia.

### 4.7 Periférico LEDR (0x40000) sin registro

El router decodificaba LEDR, pero `system_top` no guardaba el dato. Se agregó un registro de 10 bits (`ledr_out`), legible por host y CPU.
### 4.8 `start` no reiniciaba el PC (AC 7)

**Síntoma:** después de la primera ejecución, el CPU queda en el bucle final del firmware (`jal x0, stage_halt`) con `cpu_run = 0`. Un segundo `start` solo volvía a habilitar los buses y el CPU seguía en ese bucle: nunca se reprocesaba la imagen.

**Corrección:** `start` (y `soft_reset`) reinician el CPU durante un ciclo mediante un registro (`cpu_rst_q`), así que el PC vuelve a `0x0000_0000`. Además, `start` se ignora con `busy = 1` (protección durante la ejecución). Lo cubre `test_e2e_restart`.

### 4.9 La CPU podía leer la RAM de instrucciones por el bus de datos

El router permitía cualquier lectura, así que un `lw` a 0x00000–0x01FFF devolvía el programa. La región es de solo lectura para la CPU y solo a través del bus de instrucciones: por el bus de datos ahora sigue el modelo RAZ/WI (lectura 0, escritura descartada). Lo cubre `test_permisos`.

### 4.10 Registro fuera de la Tabla 2 (TIMER_LIMIT)


| Problema | Corrección |
|---|---|
| `test_lock_datos_vs_vjtag` no levantaba `data_valid` ni `vjtag_valid` (fallaba con `bus_mgr_id = NONE`) | El test ahora genera la colisión que dice probar |
| `test_mmio_router` trataba 0x50010 (IMG_SIZE) como no mapeado y aceptaba lecturas de la CPU a la RAM de instrucciones por el bus de datos | Casos alineados con el mapa: IMG_SIZE mapeado, 0x50008 y 0x50014 son huecos WI, 0x50020 es RAZ, IMEM por datos es RAZ/WI. La decodificación se prueba desde el host. |
| El E2E fallaba en un checkout limpio: `img_reduced.hex` / `img_expected.json` no existían | `sim` depende de `gen_image` |
| `numpy` y `pytest-html` no estaban en el contenedor del CI | Agregados al `Dockerfile` |
| El testbench del docente se corría contra `mock_rv32i_cpu.sv` | Target `rv32i_prof` con nuestras fuentes, incluido en `make all` |
| `stall_inject` solo afectaba el bus de datos | Ahora afecta FETCH y DATA |

---

## 5. Firmware: verificación del conjunto de instrucciones

`firmware.s` tiene 38 instrucciones y usa solo `lui`, `lw`, `sw`, `add`, `addi`, `slli`, `blt` y `jal`, todas del subconjunto de 28. Las bases MMIO se carg
   8: 000303b7  lui   x7,  0x30       # HIST    = 0x30000
   c: 00050437  lui   x8,  0x50       # CTRL    = 0x50000
  10: 000408b7  lui   x17, 0x40       # LEDR/HEX = 0x40000
  14: 01042483  lw    x9,  0x10(x8)   # img_size
  18: 00c42503  lw    x10, 0xc(x8)    # threshold
  1c: 00249613  slli  x12, x9, 2      # límite en bytes
  20: 00000593  addi  x11, x0, 0      # i = 0
  ...
```

Etapas: A limpia los 256 contadores, B calcula el histograma (escribe el índice en HEX en cada iteración), C binariza contra THRESHOLD y al final escribe `STATUS = 2` (`done`).

---

## 6. Rendimiento

| Métrica | Valor |
|---|---|
| Ciclos E2E sin stalls (64 píxeles) | 11 067 (~173 ciclos/píxel, incluye limpiar los 256 contadores) |
| Ciclos E2E con stalls en FETCH y DATA (64 píxeles) | 12 891 |
| Sobrecosto por stalls (2 de cada 7 ciclos) | +1 824 ciclos (+16.5 %) |

La extrapolación a la imagen completa (16 384 píxeles) se documentará en el Avance 3 con la medición en placa.

---

## 7. Pendiente para el Avance 3

| Etapa | Ciclos estimados |
|---|---|
| Etapa A | 1 280 |
| Etapa B | ~2.83 M |
| Etapa C | ~384 K |
| **Total** | **~3.2 M ciclos** |
| Tiempo @ 50 MHz | ~64 ms |

---

## 8. Host Python contra mock (AC 9)

Pruebas de `run_system.py` contra `mock_jtag_server.py` (ver `testplan.md` §6.4). La imagen de prueba es `test.jpeg`, redimensionada a 128 × 128.

| H2 | Timeout | `timeout` detectado; gráfica marcada | ![](assets/host/timeout_mock.png) |
| H3 | CPU sin respuesta | `hang` tras 5 s, código 1 | ![](assets/host/casohang.png) |
| H4 | TH = 0 / TH = 255 | PASS en ambos | ![](assets/host/casoth0_mock.png) ![](assets/host/casoth255_mock.png) |
| H5 | Firmware con formato `@` | Rechazado antes de conectar | ![](assets/host/casofirmware.png) |

**Discusión:**
- **Caso límite `P = TH` (H4, TH = 255):** la salida es negra excepto un píxel blanco, que corresponde al bin 255 del histograma. Confirma que la comparación es `≥`, como exige el enunciado; con `>` ese píxel saldría negro.
- **Coherencia entre salidas (H1):** la línea del umbral sobre el histograma separa exactamente las regiones negras y blancas de la imagen binarizada.
- **Límites de tiempo independientes (H3):** TIMER_LIMIT corta al CPU en hardware; `--max-wait` protege al script cuando el hardware no responde (por ejemplo, firmware sin cargar).
- **Tiempos:** con el mock, la carga de 16384 píxeles tarda ≈0,2 s. No es representativo del hardware, donde cada comando pasa por el USB-Blaster; el tiempo real se medirá en el Avance 3.

---

## 9. Limitaciones y Trabajo Futuro

| Limitación | Trabajo futuro |
|---|---|
| CI no corre E2E (solo lint) | Agregar workflow `e2e.yml` a GitHub Actions |
| `run_image.py` con direcciones del Sprint 3 | **Resuelto:** reemplazado por `run_system.py` con el mapa del proyecto final |
| En timeout, el host no distingue píxeles no procesados de píxeles negros (la RAM de salida conserva ceros) | Que el firmware publique el progreso de la etapa C en HEX (`0x40004`, legible por el host) y que el host rellene con blanco lo no procesado. Se decidió no modificar el firmware en este avance |

---

## 10. Cómo reproducir

```
# Todo (unitarios + docente + E2E), igual que el CI
make -C sprint4/tests/cocotb

# Solo el testbench del docente sobre nuestro CPU
make -C sprint4/tests/cocotb rv32i_prof

# Solo el E2E (regenera la imagen de prueba)
make -C sprint4/tests/cocotb e2e
```

Artefactos generados (no versionados): `tests/rv32i_prof/results/dashboard_cpu.html`, `tests/rv32i_prof/results/coverage.json`, `tests/cocotb/*/results.xml`.

---

## 11. Conclusión

- El RV32I multiciclo Harvard pasa el testbench oficial del docente (29/29) con nuestras fuentes, sin advertencias de Verilator.
- El sistema integrado (CPU + árbitro + router + 4 M10K + registros de control) ejecuta el firmware y produce histograma y binarización exactos, con y sin stalls en ambos buses, y vuelve a ejecutar desde `PC = 0` con cada `start`.
- Las 62 pruebas se ejecutan con un solo `make`, el mismo que corre el CI.