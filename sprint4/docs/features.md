# Features: Proyecto Final, Microcontrolador RV32I para Histograma y Binarización

**Repositorio:** `group1_ce3201_s2_g1_2026`
**Avance:** 2 (entrega 14 NOV 2026)
**Tag:** `v0.0.2-proj`
**Equipo:** Isaac Arias, Josue Perez 
**Profesores:** K. Calderón, R. García

Este documento extrae los requisitos del backlog del proyecto final, asigna un ID a cada criterio de aceptación (AC) y clasifica los módulos de sprints anteriores según si se reutilizan, se adaptan o se descartan.

---

## 1. Alcance

Sustituir la FSM dedicada del Sprint 3 por un procesador RV32I multiciclo con arquitectura Harvard, que ejecute un firmware en ensamblador para:

1. Limpiar el arreglo del histograma (256 contadores).
2. Calcular el histograma de una imagen de 128×128 píxeles (16384 palabras de 32 bits).
3. Binarizar la imagen con un umbral `THRESHOLD` en [0, 255].

El host (Python sobre vJTAG) carga el firmware y la imagen, inicia la ejecución y descarga los resultados.

---

## 2. Requisitos funcionales

### Epic 1: Microarquitectura RV32I

| ID | Requisito | Criterio de aceptación verificable | Verificación | Issue |
|---|---|---|---|---|
| F-01 | Subconjunto de 28 instrucciones | Decodificador y ruta de datos ejecutan R (10), I (11), S (1), B (4), U (1), J (1). Solo `lw`/`sw` para acceso a palabras alineadas. | Cocotb por instrucción | #118 |
| F-02 | `lui` y pseudoinstrucciones | `lui` carga los 20 bits superiores. El ensamblador traduce `li`, `mv`, `j`, `ret`, `bgt`, `ble` a las 28 nativas. | Cocotb + ensamblado de `firmware.s` | #119 |
| F-03 | Multiciclo Harvard con `ready/valid` | CU multiciclo. Dos buses independientes (fetch y datos). El CPU se congela únicamente si tiene una transacción activa (`valid=1`) y el bus correspondiente responde con `ready=0`. Un bus inactivo no congela la ejecución. | Cocotb con inyección de stall | #120 |
| F-04 | Modo paso a paso | Circuito selector del Sprint 2 (`sync_double_flop`, `edge_detector`). **`SW[0]`** elige entre reloj de 50 MHz (`0`) y avance manual (`1`). En modo manual, cada pulsación de **`KEY[1]`** avanza exactamente un ciclo de reloj de todo el sistema; una transacción `valid/ready` en curso queda congelada y se completa en el ciclo en que `ready = 1`. Con **`SW[1] = 1`** los HEX muestran el estado de la FSM y el PC en decimal (ver `architecture.md`, sección 11). | Cocotb y verificación en placa | #121 |

### Epic 2: Mapa de memoria, protección y bus

| ID | Requisito | Criterio de aceptación verificable | Verificación | Issue |
|---|---|---|---|---|
| F-05 | Permisos diferenciados en memoria de instrucciones | Host: R/W mientras el CPU está inactivo. CPU: solo lectura por su bus de instrucciones. Por el bus de datos la región sigue el modelo RAZ/WI: las lecturas devuelven 0 y las escrituras se descartan, sin bloquear el bus. | Cocotb | #122 |
| F-06 | Partición de datos e histograma | Entrada 0x10000–0x1FFFF (16384 palabras), salida 0x20000–0x2FFFF, histograma 0x30000–0x303FC (256 contadores de 32 bits). Lecturas no mapeadas devuelven 0 (RAZ). Escrituras fuera de rango se descartan. | Cocotb | #123 |
| F-07 | Registros CTRL, STATUS y THRESHOLD | `CTRL[0]=start` inicializa el PC en `0x0000_0000`, limpia `STATUS.done` y pone `busy=1`; se ignora si `busy=1` (protección durante la ejecución). `STATUS[0]=busy`, `STATUS[1]=done`. Al terminar: `done=1`, `valid=0`. `THRESHOLD` en `0x5000C`. Extensiones justificadas en `architecture.md` (sección 5.1): `IMG_SIZE` en `0x50010` y `CTRL[1]=soft_reset`. | Cocotb (E2E) | #124 |

### Epic 3: Firmware y consola Python

| ID | Requisito | Criterio de aceptación verificable | Verificación | Issue |
|---|---|---|---|---|
| F-08 | Firmware RV32I (`firmware.s`, `firmware.hex`) | Etapa A: limpia 256 contadores. Etapa B: histograma de 16384 píxeles. Etapa C: binarización (255 si `P ≥ TH`, 0 si no). Un píxel por palabra con `lw`/`sw`. Actualiza HEX con el índice y pone `done=1`. El archivo `firmware.hex` se genera con `riscv64-unknown-elf-gcc` y `objcopy` (ver `firmware/Makefile`). | Simulación end-to-end + imagen de referencia | #125 |
| F-09 | Automatización Python sobre vJTAG | Carga firmware e imagen, inicia ejecución, espera `done`, descarga histograma (256 palabras) e imagen de salida (16384 palabras), muestra original, segmentada y gráfica de barras. | Ejecución en placa | #126 |

### Epic 4: Verificación y atributos

| ID | Requisito | Criterio de aceptación verificable | Verificación | Issue |
|---|---|---|---|---|
| F-10 | Testbench Cocotb | Usar el testbench proporcionado por el docente y adaptarlo al repositorio. `testplan.md` y `results.md` documentan los resultados unitarios. | CI + documentos | #127 |
| F-11 | Prueba end-to-end | Sistema completo (CPU, árbitro, M10K) ejecuta `firmware.hex` con imagen reducida. Verifica retención de instrucciones bajo stall y exactitud de histograma e imagen de salida. | Simulación Questa/Cocotb, evidencia en `results.md` | #128 |
| F-12 | Validación con SignalTap | Captura a 50 MHz de: estados de FSM, bus PC, instrucción decodificada, `valid/ready`, `done`. Archivo `.stp` versionado. | Captura en placa | #129 |
| F-13 | Atributos DI y HI | `evidencia_atributos.md` con ALMs, registros, M10K y F_máx tomados de `.map.rpt` y `.sta.rpt`. Contraste contra el acelerador del Sprint 3. Justificación de herramientas HI. | Revisión documental | #130 |

---

## 3. Metodología, Flujo de Trabajo y Restricciones de Código

| ID | Requisito | Criterio |
|---|---|---|
| P-01 | Git workflow | Feature branches vinculadas a Issues, integración a `dev` por PR, `dev` a `main` solo por PR. Más de 20 commits de desarrollo incremental. |
| P-02 | Estilo de código | Un statement por línea, sin tabuladores, LF, `always_comb`/`assign`, `unique case` o `default`, `generate` para lógica paramétrica. Verificado por `.github/scripts/check_line_style.py`. |
| P-03 | Documentación | Todo en `sprint4/docs/`: `features.md`, `architecture.md`, `testplan.md`, `results.md`, `evidencia_atributos.md`. Cambios de estructura se documentan en `README.md`. |
| P-04 | Integración continua | GitHub Actions ejecuta Verilator y Cocotb en cada PR (`.github/workflows/gatekeeper.yml`). Cero advertencias de linter. |
| P-05 | Simulación automatizada | Scripts, `.do` o Makefile para Questa. |
| P-06 | Entregables | Tags: `v0.0.0-proj`, `v0.0.1-proj`, `v0.0.2-proj`, `v0.1.0-proj`, `v1.0.0-proj`. Todos los enlaces se entregan por TEC Digital. |

---

## 4. Mapa de memoria y permisos (Tabla 2 del backlog)

| Rango | Destino | Host | CPU |
|---|---|---|---|
| 00000–01FFF | RAM de instrucciones (8 KB, 2048 instr.) | R/W | RO (WI) |
| 10000–1FFFF | RAM imagen de entrada (64 KB, 16384 palabras) | R/W | RO (WI) |
| 20000–2FFFF | RAM imagen de salida (64 KB) | RO | R/W |
| 30000–303FC | RAM histograma (1 KB, 256 contadores de 32 bits) | RO | R/W |
| 40000 | LEDR (10 LEDs) | R/W | R/W |
| 40004 | HEX (6 displays) | R/W | R/W |
| 50000 | CTRL (bit 0: start) | R/W | RO |
| 50004 | STATUS (bit 0: busy, bit 1: done) | RO | R/W |
| 5000C | THRESHOLD (0–255) | R/W | RO |

El CPU accede a la RAM de instrucciones solo por su bus de instrucciones; por el bus de datos esa región es RAZ/WI. Las extensiones del grupo (`IMG_SIZE` en `0x50010` y `CTRL[1]=soft_reset`) no alteran ninguna dirección de la tabla y están justificadas en `architecture.md`, sección 5.1.

---

## 5. Clasificación de módulos reutilizables

Clasificación revisada contra el contenido de cada módulo (puertos, parámetros y comportamiento), no solo contra el nombre del archivo. Los módulos reutilizados sin cambios se compilan desde su sprint de origen, sin copias.

Decisiones: Reutilizar (sin cambios), Adaptar (cambios de parámetros o interfaz), Reemplazar (funcionalidad sustituida por el RV32I), Descartar (no aplica).

### 5.1 Lógica de datos y control

| Módulo | Ruta actual | Origen | Decisión | Notas |
|---|---|---|---|---|
| `alu.sv` | `sprint1/src/` | Sprint 1 | Adaptar | Debe operar a 32 bits. Verificar que incluya `SLL`, `SRL`, `SRA`, `SLT`, `SLTU` y banderas N, Z, C, V. |
| `alu_types_pkg.sv` | `sprint1/src/` | Sprint 1 | Adaptar | El enum de 3 bits de Sprint 1 no alcanza para las 28 instrucciones RV32I. Crear un paquete nuevo o ampliar el existente. |
| `regfile_32.sv` | `sprint3/src/` | Sprint 3 | Adaptar | Ya ofrece 2 puertos de lectura (`rs1`, `rs2`) y 1 de escritura, con x0 en 0. Su puerto MMIO (acceso directo del host al banco) no existe en el mapa del proyecto: la versión adaptada en `sprint4/src/` lo elimina junto con su arbitraje y conserva las 31 instancias de `register_nb`. |
| `register_nb.sv` | `sprint3/src/` | Sprint 3 | Reutilizar | Se instancia 31 veces dentro de `regfile_32` (x1–x31). PC e IR son registros propios del datapath multiciclo. |
| `hw_timer.sv` | `sprint3/src/` | Sprint 3 | Descartar | Implementaba TIMER_LIMIT, que no está en la Tabla 2 del proyecto. La protección durante la ejecución se resuelve con `start` ignorado mientras `busy=1` y `CTRL[1]=soft_reset`. |
| `custom_logic.sv` | `sprint3/src/` | Sprint 3 | Descartar | La FSM se sustituye por el RV32I. Conservar solo como referencia del algoritmo de binarización. |

### 5.2 Decodificación, memoria y bus

| Módulo | Ruta actual | Origen | Decisión | Notas |
|---|---|---|---|---|
| `bus_pkg.sv` | `sprint4/src/` | Nuevo | Nuevo | Define `mgr_id_t` (VJTAG, FETCH, DATA), compartido por el árbitro y el router para aplicar permisos por manager. |
| `mmio_router.sv` | `sprint3/src/` | Sprint 3 | Adaptar | Nuevo mapa (Sección 4). Agregar permisos por maestro y respuesta RAZ/WI. |
| `bus_arbiter.sv` | `sprint3/src/` | Sprint 3 | Adaptar | Maneja vJTAG y los dos buses del CPU (Fetch y Data). Debe garantizar la independencia Harvard de la CPU conservando la prioridad fija a vJTAG para telemetría. |
| `control_regs.sv` | `sprint3/src/` | Sprint 3 | Adaptar | CTRL (start, soft_reset), STATUS (busy, done escrito por el firmware), THRESHOLD e IMG_SIZE. `start` se ignora con `busy=1`. |
| `ram_128kb.sv` | `sprint3/src/` | Sprint 3 | Reemplazar | El Sprint 3 ya utilizaba 1 píxel por palabra de 32 bits (DATA_W=32, DEPTH=32768) en un bloque unificado. Se reemplaza por múltiples instancias de memoria dedicadas para cada región del mapa. |
| `vjtag_bus_bridge.sv` | `sprint3/src/` | Sprint 3 | Adaptar | Puente del host sobre vJTAG. Solo cambia un cast de estilo. |
| `vjtag_interface.sv` | `sprint3/blocks/vjtag_interface/` | Sprint 3 | Adaptar | Interfaz de hardware del apéndice (IR: BYPASS, WRITE, READ, SET_ADDR). Solo se reescribe el bloque de DR2 por estilo. |
| `led_hex_driver.sv` | `sprint3/src/` | Sprint 3 | Descartar | Sus registros (LEDR de 10 bits, HEX de 24 bits) se implementan directamente en `system_top` como dos registros escritos por el bus. |
| `bcd2seven_seg_decoder.sv`, `bcd2seven_seg_pkg.sv` | `sprint3/blocks/bcd2seven/` | Sprint 3 | Descartar | Solo decodifica un dígito BCD a siete segmentos. La visualización del índice en decimal en HEX (F-08) requiere además la conversión de binario a BCD, que se implementa en `hex_display.sv` (Avance 3). |
| `top_level.sv` | `sprint3/src/` | Sprint 3 | Reemplazar | El top de este proyecto integra CPU, árbitro, memorias y periféricos. |

### 5.3 Módulos de sprints previos sin uso directo

| Módulo | Ruta actual | Origen | Decisión | Notas |
|---|---|---|---|---|
| `sync_double_flop.sv`, `edge_detector.sv`, `reset_bridge.sv` | `sprint2/src/` | Sprint 2 | Reutilizar | Selector de modo de F-04: sincronizan `SW[0]` y `KEY[1]` y generan un pulso de un ciclo por pulsación. |
| `ctrl_decoder.sv`, `const_bank.sv` | `sprint1/src/` | Sprint 1 | Descartar | Reemplazados por el decodificador RV32I. |
| `display_mux.sv`, `bin_to_bcd.sv`, `seg7_decoder.sv` | `sprint1/src/` | Sprint 1 | Evaluar | Pueden servir para mostrar el índice en HEX. |
| `parity_checker_*.sv` | `sprint0/src/` | Sprint 0 | Descartar | No aporta a este proyecto. |

### 5.4 Infraestructura

| Elemento | Ruta actual | Decisión | Notas |
|---|---|---|---|
| Makefile | `Makefile` (raíz) | Reutilizar | Revisar targets para `sprint4`. |
| Script de simulación | `run_sim.ps1` | Reutilizar | Verificar compatibilidad con Questa en Windows. |
| Dockerfile y devcontainer | `Dockerfile`, `.devcontainer/` | Adaptar | Entorno reproducible para CI y local. Se agregan `numpy` (ground truth del E2E) y `pytest-html` (dashboard del testbench del docente). |
| Toolchain del firmware | `sprint4/firmware/Makefile` | Nuevo | `riscv64-unknown-elf-gcc` con `-march=rv32i -mabi=ilp32` ensambla y enlaza `firmware.s` con `firmware.ld`; `riscv64-unknown-elf-objcopy -O verilog` genera `firmware.hex`; `convert_hex.py` produce `firmware_pure.hex` (una palabra por línea) para `$readmemh`; `objdump -d` genera el desensamblado de verificación. |
| Gatekeeper CI | `.github/workflows/gatekeeper.yml` | Adaptar | Agregar Verilator y Cocotb para `sprint4/`. |
| Verificación de estilo | `.github/scripts/check_line_style.py` | Reutilizar | Obligatorio para P-02. |
| Parser de logs | `sprint*/tests/sv/parse_logs.py` | Reutilizar | Usar la versión de sprint3, la más reciente. |
| Scripts de host | `sprint3/scripts/jtag_fpga.py`, `jtag_server.tcl`, `consola.py`, `run_image.py` | Adaptar | Base para F-09. Cambiar protocolo a imagen de 16384 palabras y lectura de histograma. |
| Plantilla SDC | `sprint*/quartus/*.sdc` | Adaptar | `create_clock` a 50 MHz y `set_max_delay` si aplica. |
| **Reportes de Quartus** | `sprint4/output_files/` | **Reemplazar** | **Los reportes actuales provienen de la síntesis de un `top_level.sv` sin lógica: solo demuestran que el proyecto de Quartus compila, no validan nada del diseño. Se regeneraron con el sistema integrado en el Avance 3 (Quartus Prime 25.1).** |