# Features: Proyecto Final, Microcontrolador RV32I para Histograma y Binarización

**Repositorio:** `group1_ce3201_s2_g1_2026`
**Equipo:** Isaac Arias, Josue Perez
**Profesores:** K. Calderón, R. García

Este documento extrae los requisitos del enunciado, asigna un identificador a cada criterio de aceptación (AC) y clasifica los módulos de sprints anteriores según se reutilicen, adapten, reemplacen o descarten. Se actualizó con las decisiones implementadas.

---

## 1. Alcance

Sustituir la FSM dedicada del Sprint 3 por un procesador RV32I multiciclo Harvard que ejecute un firmware en ensamblador para:

1. Limpiar el arreglo del histograma (256 contadores).
2. Calcular el histograma de una imagen de 128×128 píxeles (16384 palabras de 32 bits).
3. Binarizar la imagen con un umbral `THRESHOLD` en [0, 255].

El host (Python sobre vJTAG) carga el firmware y la imagen, inicia la ejecución y descarga los resultados.

---

## 2. Requisitos funcionales

### Epic 1: Microarquitectura RV32I

| ID | Requisito | Criterio de aceptación verificable | Verificación | Issue |
|---|---|---|---|---|
| F-01 | Subconjunto de 28 instrucciones | Decodificador y ruta de datos ejecutan R (10), I (11), S (1), B (4), U (1), J (1). Solo `lw` y `sw` para acceso a palabras alineadas. | Cocotb por instrucción | #118 |
| F-02 | `lui` y pseudoinstrucciones | `lui` carga los 20 bits superiores. El ensamblador traduce `li`, `mv`, `j`, `ret`, `bgt`, `ble` a las 28 nativas. | Cocotb y ensamblado de `firmware.s` | #119 |
| F-03 | Multiciclo Harvard con `ready/valid` | CU multiciclo. Dos buses independientes (fetch y datos). El CPU se congela únicamente si tiene una transacción activa (`valid = 1`) y el bus correspondiente responde `ready = 0`. | Cocotb con inyección de stall | #120 |
| F-04 | Modo paso a paso | `SW[0]` elige entre reloj de 50 MHz (`0`) y avance manual (`1`). En modo manual, cada pulsación de `KEY[1]` avanza un estado de la FSM del CPU; el bus, las memorias, los registros y el puente vJTAG siguen a 50 MHz, y el host puede leer y escribir MMIO mientras el CPU está detenido. Con `SW[1] = 1` los HEX muestran el estado de la FSM y el PC en decimal (`architecture.md`, sección 11). | Cocotb y placa | #121 |

### Epic 2: Mapa de memoria, protección y bus

| ID | Requisito | Criterio de aceptación verificable | Verificación | Issue |
|---|---|---|---|---|
| F-05 | Permisos en la memoria de instrucciones | Host: R/W mientras el CPU está inactivo. CPU: solo lectura por su bus de instrucciones; por el bus de datos la región sigue el modelo RAZ/WI (lecturas devuelven 0, escrituras descartadas, sin bloquear el bus). | Cocotb | #122 |
| F-06 | Partición de datos e histograma | Entrada `0x10000`–`0x1FFFF` (16384 palabras), salida `0x20000`–`0x2FFFF`, histograma `0x30000`–`0x303FC` (256 contadores de 32 bits). Lecturas no mapeadas devuelven 0 (RAZ); escrituras fuera de rango se descartan. | Cocotb | #123 |
| F-07 | Registros CTRL, STATUS y THRESHOLD | `CTRL[0] = start` inicializa el PC en `0x0000_0000`, limpia `STATUS.done` y pone `busy = 1`; se ignora si `busy = 1` (protección durante la ejecución). `STATUS[0] = busy`, `STATUS[1] = done`. Al terminar: `done = 1` y `valid = 0`. `THRESHOLD` en `0x5000C`. Extensiones justificadas en `architecture.md`, sección 5.1: `IMG_SIZE` en `0x50010` y `CTRL[1] = soft_reset`. | Cocotb (E2E) | #124 |

### Epic 3: Firmware y consola Python

| ID | Requisito | Criterio de aceptación verificable | Verificación | Issue |
|---|---|---|---|---|
| F-08 | Firmware RV32I (`firmware.s`, `firmware.hex`) | Etapa A: limpia 256 contadores. Etapa B: histograma de 16384 píxeles. Etapa C: binarización (255 si `P ≥ TH`, 0 si no). Un píxel por palabra con `lw` y `sw`. Actualiza HEX con el índice y pone `done = 1`. Variante para paso a paso: `firmware_sin_hist.s`, solo con la binarización. | E2E con imagen de referencia | #125 |
| F-09 | Automatización Python sobre vJTAG | Carga firmware e imagen, inicia la ejecución, espera `done`, descarga el histograma (256 palabras) y la imagen de salida (16384 palabras), y muestra la original, la segmentada y la gráfica de barras. | Ejecución en placa | #126 |

### Epic 4: Verificación y atributos

| ID | Requisito | Criterio de aceptación verificable | Verificación | Issue |
|---|---|---|---|---|
| F-10 | Testbench del docente | Se usa el testbench proporcionado sin modificar sus archivos; la adaptación consiste en pasarle las fuentes del equipo con `VERILOG_SOURCES`. `testplan.md` identifica qué escenarios se validan con Questa y cuáles con Cocotb, y `results.md` documenta los resultados. | CI y documentos | #127 |
| F-11 | Prueba end-to-end | Sistema completo (CPU, árbitro, M10K) ejecuta `firmware.hex` con imagen reducida. Verifica retención de instrucciones bajo stall y exactitud de histograma e imagen de salida. | Cocotb y Questa | #128 |
| F-12 | Validación con SignalTap | Captura a 50 MHz de: estados de la FSM, bus PC, instrucción, `valid/ready` y `done`. Archivo `.stp` versionado. | Captura en placa | #129 |
| F-13 | Atributos DI y HI | `evidencia_atributos.md` con ALMs, registros, M10K y Fmax de `.map.rpt` y `.sta.rpt`, contraste con el acelerador del Sprint 3 y justificación de las herramientas. | Revisión documental | #130 |

---

## 3. Metodología y restricciones del enunciado

| Requisito | Criterio |
|---|---|
| Git | Ramas `feature/*` ligadas a Issues, integración a `dev` por pull request revisado por ambos integrantes, `dev` a `main` solo por pull request. Más de 20 commits. |
| Estilo de código | Directrices de estilo del curso: una sentencia por línea, `always_comb` y `assign`, `unique case` o `default`. Lo verifica `.github/scripts/check_line_style.py`. |
| Documentación | Todo en `sprint4/docs/`: `features.md`, `architecture.md`, `testplan.md`, `results.md` y `evidencia_atributos.md`. Los cambios de estructura se documentan en `README.md`. |
| Integración continua | GitHub Actions ejecuta Verilator y Cocotb en cada pull request (`.github/workflows/gatekeeper.yml`), sin advertencias del linter. |
| Simulación automatizada | Scripts, `.do` o Makefile para Questa. |
| Entregables | Tags `v0.0.0-proj`, `v0.0.1-proj`, `v0.0.2-proj`, `v0.1.0-proj` y `v1.0.0-proj`, entregados por enlace en el TEC Digital. |

---

## 4. Mapa de memoria y permisos (Tabla 2 del enunciado)

| Rango | Destino | Host | CPU |
|---|---|---|---|
| 00000–01FFF | RAM de instrucciones (8 KB, 2048 instrucciones) | R/W | RO (WI) |
| 10000–1FFFF | RAM de imagen de entrada (64 KB, 16384 palabras) | R/W | RO (WI) |
| 20000–2FFFF | RAM de imagen de salida (64 KB) | RO | R/W |
| 30000–303FC | RAM de histograma (1 KB, 256 contadores de 32 bits) | RO | R/W |
| 40000 | LEDR (10 LEDs) | R/W | R/W |
| 40004 | HEX (6 displays) | R/W | R/W |
| 50000 | CTRL (bit 0: start) | R/W | RO |
| 50004 | STATUS (bit 0: busy, bit 1: done) | RO | R/W |
| 5000C | THRESHOLD (0–255) | R/W | RO |

El CPU accede a la RAM de instrucciones solo por su bus de instrucciones; por el bus de datos esa región es RAZ/WI. Las extensiones del grupo (`IMG_SIZE` en `0x50010` y `CTRL[1] = soft_reset`) no alteran ninguna dirección de la tabla (`architecture.md`, sección 5.1).

---

## 5. Clasificación de módulos de sprints anteriores

La clasificación se hizo contra el contenido de cada módulo (puertos, parámetros y comportamiento), no solo contra el nombre. Decisiones: **Reutilizar** (sin cambios), **Adaptar** (cambios de parámetros, interfaz o estilo), **Reemplazar** (la función la asume otro bloque), **Descartar** (no aplica).

### 5.1 Lógica de datos y control

| Módulo | Ruta | Decisión | Notas |
|---|---|---|---|
| `alu.sv`, `alu_types_pkg.sv` | `sprint1/src/` | Adaptar | Se compilan desde `sprint1/src/`, sin copia. `WIDTH` = 32 por parámetro y el adaptador `alu_rv32i.sv` (`sprint4/src/`) agrega `SLT` y `SLTU` con un código de operación de 4 bits. |
| `regfile_32.sv` | `sprint3/src/` | Reutilizar | Se compila desde `sprint3/src/`, sin copia. `datapath` conecta la escritura del CPU al puerto de la FSM y deja inactivo el puerto MMIO (`mmio_valid = 0`), porque el mapa no expone los registros. Los avisos de lint del módulo original se exceptúan en `tests/cocotb/waivers.vlt`. |
| `register_nb.sv` | `sprint3/src/` | Reutilizar | Se compila desde `sprint3/src/`, sin copia. |
| `hw_timer.sv` | `sprint3/src/` | Descartar | Implementaba `TIMER_LIMIT`, que no está en la Tabla 2. |
| `custom_logic.sv` | `sprint3/src/` | Descartar | La FSM se sustituye por el RV32I. |
| `register_bank.sv`, `register_16b.sv` | `sprint2/src/` | Descartar | Banco de 16 bits reemplazado por `regfile_32`. |
| `input_fsm.sv`, `exec_fsm.sv` | `sprint2/src/` | Descartar | El control lo asume `control_unit`. |

### 5.2 Decodificación, memoria, bus y visualización

| Módulo | Ruta | Decisión | Notas |
|---|---|---|---|
| `bus_pkg.sv` | `sprint4/src/` | Nuevo | Define `mgr_id_t`, las bases MMIO y las constantes de los registros de control. |
| `mmio_router.sv` | `sprint3/src/` | Adaptar | Nuevo mapa (sección 4), permisos por manager y respuesta RAZ/WI. |
| `bus_arbiter.sv` | `sprint3/src/` | Adaptar | Tres managers (vJTAG, datos, fetch) con prioridad fija y lock. |
| `control_regs.sv` | `sprint3/src/` | Adaptar | Se compila desde `sprint3/src/`, sin copia. El adaptador `control_regs_rv32i.sv` (`sprint4/src/`) ignora `start` con `busy = 1`, genera `done` con la escritura del firmware en `STATUS[1]`, deja `0x50008` en RAZ/WI y agrega `IMG_SIZE`. |
| `ram_128kb.sv` | `sprint3/src/` | Reemplazar | Cuatro instancias de `ram_m10k`, una por región. |
| `vjtag_bus_bridge.sv` | `sprint3/src/` | Reutilizar | Se compila desde `sprint3/src/`, sin copia. |
| `vjtag_interface.sv` | `sprint3/blocks/vjtag_interface/` | Reutilizar | Se compila desde su carpeta del Sprint 3, sin copia. |
| `led_hex_driver.sv` | `sprint3/src/` | Descartar | LEDR y HEX son dos registros en `system_top`. |
| `bcd2seven_seg_decoder.sv`, `bcd2seven_seg_pkg.sv` | `sprint3/blocks/bcd2seven/` | Descartar | Solo decodifican un dígito BCD; no convierten de binario a BCD. |
| `bin_to_bcd.sv`, `seg7_decoder.sv` | `sprint1/src/` | Descartar | No se reutilizaron, aunque hacen funciones equivalentes y son parametrizables. `hex_display.sv` implementa por su cuenta la conversión de binario a BCD y la decodificación a siete segmentos. |
| `top_level.sv` | `sprint3/src/` | Reemplazar | El top del proyecto integra CPU, árbitro, memorias, vJTAG y periféricos. |
| `hex_display.sv`, `hex_view.sv`, `step_clock.sv` | `sprint4/src/` | Nuevo | Displays en decimal, selección entre índice y estado del CPU, y habilitación del reloj del CPU en paso a paso. |
| `cpu_step_adapter.sv` | `sprint4/src/` | Nuevo | Retiene la respuesta del bus mientras el CPU está detenido. |
| `rv32i_cpu.sv`, `control_unit.sv`, `datapath.sv`, `cpu_pkg.sv` | `sprint4/src/` | Nuevo | CPU multiciclo Harvard: unidad de control, ruta de datos y definiciones. |
| `system_top.sv` | `sprint4/src/` | Nuevo | Sistema completo sin pines. |

### 5.3 Selector de modo, reset y otros

| Módulo | Ruta | Decisión | Notas |
|---|---|---|---|
| `sync_double_flop.sv`, `edge_detector.sv`, `reset_bridge.sv` | `sprint2/src/` | Reutilizar | Se compilan desde `sprint2/src/`, sin copia. Sincronizan `SW[0]` y `KEY[1]`, generan un pulso por pulsación y sincronizan el reset. |
| `ctrl_decoder.sv`, `const_bank.sv`, `display_mux.sv` | `sprint1/src/` | Descartar | Reemplazados por el decodificador RV32I y por `hex_display`. |
| `parity_checker_*.sv` | `sprint0/src/` | Descartar | No aplica a este proyecto. |
| `top_level.sv` | `sprint1/src/`, `sprint2/src/` | Reemplazar | El proyecto tiene su propio top (`sprint4/src/top_level.sv`). |

### 5.4 Infraestructura

| Elemento | Decisión | Notas |
|---|---|---|
| `Makefile` raíz, `Dockerfile`, `.devcontainer/` | Reutilizar | El `Makefile` toma todos los `sprint*/tests` por comodín. El `Dockerfile` agrega `numpy` y `pytest-html` para el E2E y el tablero del testbench del docente. |
| `.github/workflows/gatekeeper.yml` | Adaptar | Ejecuta Verilator y Cocotb para `sprint4/`. Además de los pull requests, corre en los push a `main` y en los tags `v*`. |
| `check_line_style.py` | Reutilizar | Verifica una sentencia por línea en `sprint4/src/`. |
| `tests/sv/parse_logs.py` | Adaptar | Se agregan a la versión del Sprint 3 el hash `SOURCES_SHA256` de las fuentes y la opción `--verify`. |
| `jtag_fpga.py`, `jtag_server.tcl` | Reutilizar | Se usan desde `sprint3/scripts/`, sin copia. `run_system.py` agrega esa carpeta a la ruta de importación y el servidor se levanta con `quartus_stp -t sprint3/scripts/jtag_server.tcl`. |
| `run_system.py`, `mock_jtag_server.py` | Nuevo | Script del host (F-09) y servidor simulado para pruebas sin placa. |
| `consola.py` | Nuevo | Consola interactiva: lectura y escritura de MMIO, `start`, soft reset, elección del firmware y procesamiento de una imagen con `run_system.py`. |
| `quartus/top_level.sdc` | Nuevo | `CLOCK_50` a 20 ns, grupos asíncronos con `altera_reserved_tck` y rutas falsas de entradas y salidas. |
| Toolchain del firmware | Nuevo | `firmware/Makefile`: `riscv64-unknown-elf-gcc` con `-march=rv32i -mabi=ilp32` ensambla y enlaza `firmware.s` con `firmware.ld`; `objcopy -O verilog` genera `firmware.hex`; `convert_hex.py` produce `firmware_pure.hex` para `$readmemh`. El mismo flujo genera `firmware_sin_hist.hex` y `firmware_sin_hist_pure.hex`. |
| `sprint4/output_files/` | Reemplazar | Los reportes iniciales eran de un `top_level.sv` vacío; se regeneraron con el sistema integrado en Quartus Prime 25.1. |
