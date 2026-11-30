# Plan de pruebas: Sprint 4

**Proyecto:** Microcontrolador RV32I para cálculo de histograma y binarización
**Curso:** CE-3201 Taller de Diseño Digital, Grupo 1
**Fecha:** noviembre de 2026

---

## 1. Alcance

Este plan describe cómo se verifica cada criterio de aceptación del proyecto (AC 1 a AC 13) y qué escenarios se resuelven con Cocotb y cuáles con Questa (AC 10). Los resultados se reportan en `results.md`.

| Componente | Verificación |
|---|---|
| Las 28 instrucciones del CPU | Testbench del docente |
| Módulos del RTL (ALU, árbitro, unidad de control, enrutador, RAM, CPU, selector de reloj, displays HEX) | Cocotb por módulo |
| Sistema completo (CPU, árbitro, enrutador, 4 RAM M10K, registros de control) | E2E en Cocotb y `tb_system_top.sv` en Questa |
| Firmware de tres etapas y variante sin histograma | E2E con imagen reducida |
| Scripts del host (`run_system.py`, `consola.py`) | Servidor simulado (`mock_jtag_server.py`) y placa |
| Síntesis, temporización, ejecución en placa y SignalTap | Quartus Prime Lite 25.1 y DE10-Standard |

---

## 2. Estrategia

### 2.1 Herramientas

| Herramienta | Uso |
|---|---|
| Verilator 5.051 (rev `490bd38`) | Lint `-Wall` y simulación RTL (backend de Cocotb) |
| Cocotb 2.0.1 | Pruebas por módulo, E2E y testbench del docente |
| numpy 2.5.4 | Referencia independiente del histograma y la binarización |
| pytest 9.1.1 y pytest-html 4.2.0 | Tablero de cobertura del testbench del docente |
| Questa Altera Starter FPGA Edition 2025.2 | Testbench de sistema en `tests/sv/` y formas de onda (trazas VCD convertidas con `vcd2wlf`) |
| `riscv64-unknown-elf-gcc` | Ensamblado del firmware |
| Quartus Prime Lite 25.1 | Síntesis, temporización y programación de la DE10-Standard |
| SignalTap | Captura de señales en placa |

Las versiones del contenedor están en el `Dockerfile` y en el `README.md`.

### 2.2 Criterios

1. Cada prueba compara contra un valor esperado calculado de forma independiente, nunca contra la salida del propio diseño.
2. En el E2E, `numpy.bincount` y la comparación `img >= TH` generan el resultado esperado. La imagen de prueba usa una semilla fija (`SEED = 42` en `img_gen.py`).
3. Un resultado aprobado se contrasta con formas de onda (secciones 5 y 6) y con inyección de defectos en el RTL (sección 7). El modelo de ciclos del firmware se compara con la simulación (sección 4.4).
4. En el RTL, las direcciones MMIO y los anchos son constantes con nombre (`bus_pkg`, `cpu_pkg`). En el E2E, las direcciones, los periodos y los límites de ciclos son constantes con nombre al inicio de `test_e2e.py`.

---

## 3. Pruebas por módulo

Cada módulo tiene su directorio en `sprint4/tests/cocotb/<módulo>/`.

| Módulo | Pruebas | Cobertura |
|---|---|---|
| `alu` | 5 | `alu_rv32i` sobre la ALU del Sprint 1: 10 operaciones y banderas Zero, Negative, Carry y Overflow |
| `bus_arbiter` | 9 | Prioridad vJTAG > datos > fetch, lock de la concesión, fetch sin escritura |
| `control_unit` | 5 | Transiciones de la FSM (stall, tipo R, `lw`, `sw`) |
| `mmio_router` | 3 | Decodificación de las 7 regiones, permisos por manager, WI y RAZ (incluye IMEM leída por el bus de datos y los huecos `0x50008` y `0x50014`) |
| `ram_m10k` | 6 | Protocolo de lectura y escritura, latencia de `ready`, `$readmemh` |
| `rv32i_cpu` | 2 | CPU aislado: `addi` más `sw`, y stall en el bus de instrucciones |
| `step_clock` | 15 | Sección 9 |
| `hex_display` | 5 | Valor 0, patrón de cada dígito, los 16384 índices de la imagen, bits bajos ignorados y límite de 18 bits |
| `hex_view` | 4 | Sección 9 |

**Criterio de aprobación:** todas las pruebas del módulo terminan sin aserciones fallidas.

---

## 4. Sistema completo (AC 7, AC 11)

### 4.1 Estructura

```
tests/cocotb/e2e/
├── tb_top.sv          # instancia system_top y accesos a las memorias
├── test_e2e.py        # 5 pruebas: basic, stalls, restart, sin_histograma, cycle_model
├── img_gen.py         # genera img_reduced.hex e img_expected.json
└── Makefile
```

Configuración común: imagen de 64 píxeles (en lugar de 16384), `THRESHOLD = 128`, `IMG_SIZE = 64` (extensión del grupo: el mismo firmware procesa 16384 en la placa) y `firmware_pure.hex`. `img_reduced.hex` e `img_expected.json` se generan al simular y no se versionan.

### 4.2 `test_e2e_basic`

Se aplica reset, se escriben `IMG_SIZE` y `THRESHOLD`, se da `start` y se espera `done_flag = 1` (máximo 200 000 ciclos). Se compara `HIST[0..255]` contra `numpy.bincount(img, minlength=256)` e `IMG_OUT[0..63]` contra `(img >= 128) * 255`.

**Criterio:** 0 discrepancias, `done` escrito y `cpu_run` en 0 al terminar.

### 4.3 `test_e2e_with_stalls` (retención de instrucciones)

Igual que la anterior, con `stall_inject` en alto 2 de cada 7 ciclos (5 en bajo y 2 en alto). El stall fuerza `ready = 0` cuando el bus lo tiene el CPU, en el bus de instrucciones y en el de datos; el host nunca recibe stall. Si se perdiera o repitiera una instrucción, el histograma o la binarización no serían exactos.

**Criterio:** 0 discrepancias, `done_flag = 1` y menos de 400 000 ciclos.

### 4.3.1 `test_e2e_restart` (AC 7)

1. Primera ejecución completa con `THRESHOLD = 128`.
2. El host cambia `THRESHOLD` a 64 y da `start` otra vez; justo después `done_flag = 0` y `busy_flag = 1`.
3. A mitad de la segunda ejecución el host escribe `start` de nuevo.

Se verifica que `start` reinicia el PC en `0x0000_0000` (sin ello el CPU seguiría en el bucle final), que limpia `STATUS.done` y que con `busy = 1` se ignora.

**Criterio:** resultados exactos con el nuevo umbral y segunda ejecución con menos de 100 ciclos más que la primera.

### 4.3.2 `test_e2e_sin_histograma`

El host carga `firmware_sin_hist_pure.hex`, pone el histograma en cero y da `start`.

**Criterio:** `done_flag = 1`, HEX termina en el desplazamiento del último píxel, la binarización es exacta y los 256 contadores siguen en cero. Al final la prueba restaura `firmware_pure.hex`, porque la IMEM conserva su contenido entre pruebas.

### 4.4 `test_e2e_cycle_model`

Contrasta la ecuación de costo del firmware (`results.md`, sección 3.3) con la simulación. Para `N` = 16, 32 y 64 píxeles, una corrutina registra en cada ciclo la entrada de `fetch`, el estado de la FSM, el PC, el IR y la dirección de datos. La traza se divide en instrucciones (cada entrada a `FETCH` abre una), se clasifican por opcode y, en los `lw`, por región, y se acumula el costo por etapa.

**Criterio:** cada instrucción cuesta lo que indica la tabla de CPI (ALU 5, `lui` 4, salto 4, `jal` 4, `lw` a RAM 7, `lw` a registros de control 6, `sw` 5) y los ciclos por etapa son iguales a los del modelo. La ubicación de las etapas se define con índices de instrucción (`FW_STAGE_*_IDX`): si cambia `firmware.s`, la prueba falla hasta actualizarlos.

---

## 5. Testbench del docente (AC 1, AC 10)

`sprint4/tests/rv32i_prof/` se usa sin modificar. Por defecto compila su CPU de referencia (`sv/mock_cpu/mock_rv32i_cpu.sv`); el objetivo `rv32i_prof` de `tests/cocotb/Makefile` le pasa `VERILOG_SOURCES` con las fuentes del equipo, de modo que el DUT es `rv32i_cpu`. Ese objetivo forma parte de `make all` y del CI.

```bash
make -C sprint4/tests/cocotb rv32i_prof
```

**Criterio:** 29 de 29 pruebas y 29 de 29 bins de cobertura en `results/dashboard_cpu.html`.

**Revisión por formas de onda.** La traza se genera sin modificar el testbench:

```bash
make -C sprint4/tests/cocotb rv32i_prof VERILATOR_TRACE=1      # genera tests/rv32i_prof/dump.vcd
cd sprint4/tests/sv
vcd2wlf ../rv32i_prof/dump.vcd rv32i_prof.wlf
vsim -view rv32i_prof.wlf -do wave_rv32i_cpu.do
```

`wave_rv32i_cpu.do` agrupa y colorea las señales, muestra los estados y opcodes por nombre y coloca cursores en el fin del reset y en el fin de la primera instrucción. En la onda se revisa: secuencia de estados por clase de instrucción, PC constante mientras `ready = 0`, `dmem_valid` sostenido hasta `dmem_ready` e `illegal_instruction` solo en la prueba de decodificación ilegal.

---

## 6. Qué se verifica en Questa y qué en Cocotb (AC 10)

Cocotb cubre cada módulo aislado, las 28 instrucciones y la exactitud matemática del E2E. Questa (`tests/sv/tb_system_top.sv`) cubre las interacciones entre managers del sistema completo, que dependen del orden ciclo a ciclo en el bus y se revisan sobre formas de onda:

| Escenario | Motivo |
|---|---|
| El host lee `STATUS` en un bucle mientras el firmware corre | Colisión real vJTAG contra CPU en el árbitro (prioridad y lock) |
| El host escribe IMEM con el CPU corriendo | Protección de la memoria de instrucciones durante la ejecución |
| El host escribe IMG_OUT | Solo lectura para el host (WI) |
| Lectura de `0x50008` | Dirección no mapeada (RAZ) |
| Segunda ejecución con otro umbral y stalls en ambos buses | Reinicio con `start` y retención de instrucciones bajo stall |
| `illegal_instruction` durante todo el test | El firmware no ejecuta nada fuera de las 28 instrucciones |

El host carga la imagen (256 píxeles) por el bus, igual que lo hace el script de Python. El testbench calcula el histograma y la binarización esperados y los compara con lo que lee el host de `HIST` e `IMG_OUT`.

```powershell
cd sprint4\tests\sv
vsim -c -do run_questa.do -l transcript.log       # simulación
python parse_logs.py transcript.log               # genera questa_test_summary.log
vsim -view system_top.wlf -do wave_system_top.do  # formas de onda para capturas
```

`wave_system_top.do` colorea las señales por grupo (reloj y control, CPU, bus de instrucciones, bus de datos, árbitro y host) y coloca cursores en el fin del reset y en el `start` y el `done` de cada ejecución. `parse_logs.py` escribe `questa_test_summary.log` con la versión del simulador, el commit y un hash (`SOURCES_SHA256`) del RTL, el testbench y el firmware; el CI lo recalcula y falla si alguna fuente cambió sin volver a correr Questa.

**Lint.** `make -C sprint4/tests/cocotb lint` corre `verilator --lint-only -Wall` sobre el RTL del sistema (incluido `cpu_step_adapter`), `hex_display`, `hex_view`, `sync_double_flop`, `edge_detector`, `reset_bridge`, `vjtag_interface`, `vjtag_bus_bridge` y `step_clock`. Este último se revisa con el modelo de simulación de ALTCLKCTRL, con los avisos de nombre de archivo y de elementos sin uso desactivados por causa del modelo. `top_level` queda fuera porque depende del IP vJTAG. `tests/cocotb/waivers.vlt` exceptúa avisos solo en archivos que se compilan sin modificar desde sprints anteriores: `EOFNEWLINE` y `UNUSEDSIGNAL` en `regfile_32.sv`, `EOFNEWLINE` y `UNUSEDSIGNAL` en `control_regs.sv` y `EOFNEWLINE` en `alu_types_pkg.sv`. Es el primer objetivo de `make all`: cualquier advertencia detiene la regresión y el CI.

---

## 7. Validación de las pruebas por mutación

`tests/mutation/mutate_check.py` copia el proyecto a un directorio temporal, aplica una mutación puntual al RTL, ejecuta la suite que debe detectarla y exige que alguna prueba falle. Una mutación que sobrevive indica una prueba que no verifica lo que declara.

```bash
make -C sprint4/tests/cocotb mutation     # no forma parte de make all
```

| Id | Defecto | Suite que debe detectarlo |
|---|---|---|
| M01, M02 | `beq` y `bge` con la condición invertida | `rv32i_prof` |
| M03 | la FSM sale de `FETCH` sin esperar `imem_ready` | `e2e` |
| M05 | el árbitro no mantiene el lock | `bus_arbiter` |
| M06 | el CPU accede a IMEM por el bus de datos | `mmio_router` |
| M07 | el CPU escribe `THRESHOLD` | `mmio_router` |
| M08 | `start` no reinicia el PC | `e2e` |
| M09 | `start` aceptado con `busy = 1` | `e2e` |
| M10, M11 | `slt` sin signo, `sra` sin conservar el signo | `alu` |
| M12 | el PC avanza con una escritura pendiente | `e2e` |
| M13 | el adaptador no retiene la respuesta del bus con el CPU detenido | `step_clock` |

La numeración no incluye un M04.

**Criterio:** 12 de 12 mutaciones detectadas y las suites sin mutar aprobadas antes de empezar. Dos mutaciones equivalentes (quitar `imem_ready` del IR o `dmem_ready` del latch de lectura) se descartan porque la FSM mantiene la señal hasta `ready`. La limitación del modelo de stall (una escritura perdida en `MEM_WRITE` no se detecta) está en `results.md`, sección 5.3.

---

## 8. Host Python (AC 9)

### 8.1 Flujo

El host (`sprint4/scripts/run_system.py`) se comunica con la FPGA por el servidor TCL (`sprint3/scripts/jtag_server.tcl`, puerto TCP 2540), que traduce cada comando a desplazamientos JTAG hacia `vjtag_interface`, `vjtag_bus_bridge`, el árbitro y el enrutador.

```mermaid
sequenceDiagram
    participant H as run_system.py
    participant S as jtag_server.tcl (o mock)
    participant F as FPGA (vJTAG → bus)

    H->>S: READ STATUS
    alt busy = 1
        H->>S: WRITE CTRL = 2 (soft reset)
    end
    loop cada instrucción (38, o 21 sin histograma)
        H->>S: WRITE 0x00000 + 4i ← firmware[i]
    end
    H->>S: READ muestras (verificación)
    loop 16384 píxeles
        H->>S: WRITE 0x10000 + 4i ← pixel[i]
    end
    H->>S: READ estado del puente (overrun)
    H->>S: WRITE IMG_SIZE, THRESHOLD
    H->>S: READ (verificación de configuración)
    H->>S: WRITE CTRL = 1 (START)
    S->>F: el CPU ejecuta el firmware
    loop cada 100 ms
        H->>S: READ STATUS
    end
    opt sin --sin-histograma
        H->>S: READ 256 × HIST (0x30000)
    end
    H->>S: READ 16384 × IMG_OUT (0x20000)
    H->>H: validar contra NumPy
    H->>S: WRITE LEDR (PASS o FAIL)
    H->>H: graficar
```

Protocolo del servidor (una línea por comando, direcciones y datos en binario de 32 bits): `WRITE <addr> <data>` no responde; `READ <addr>` responde 8 dígitos hexadecimales y `\n`.

### 8.2 Contrato host-hardware

| Dirección | Registro | Uso del host | Observación |
|---|---|---|---|
| `0x00000` | RAM de instrucciones | Carga `firmware_pure.hex` (una palabra por línea, contigua desde 0) | El enrutador ignora la escritura si `busy = 1` (AC 5): el host lee `STATUS` y aplica soft reset antes de cargar |
| `0x10000` | Imagen de entrada | Carga 16384 píxeles | Verificación de la primera, la media y la última palabra |
| `0x20000` | Imagen de salida | Descarga 16384 palabras | Solo lectura para el host |
| `0x30000` | Histograma | Descarga 256 contadores | Solo lectura para el host |
| `0x40000` | LEDR | `0x3FF` = PASS, `0x201` = FAIL | |
| `0x50000` | CTRL | `1` = start, `2` = soft reset | |
| `0x50004` | STATUS | Polling: bit 0 busy, bit 1 done | |
| `0x5000C` | THRESHOLD | Umbral 0 a 255 | |
| `0x50010` | IMG_SIZE | 16384 | Con 0 el firmware procesa un solo píxel |
| `0xFFFFFFF0` | Estado del puente | Se revisa `overrun` después de la carga | Lo intercepta `vjtag_bus_bridge`; no llega al bus |

Los registros de configuración se leen de vuelta antes de `start` para detectar una escritura perdida.

### 8.3 Estrategia

| Nivel | Herramienta | Valida | No valida |
|---|---|---|---|
| Local | `mock_jtag_server.py` | Protocolo TCP, carga y verificación, permisos (mismas reglas que el enrutador), polling, descarga, validación y gráficas | El firmware real ni el hardware: el mock usa un modelo en Python del algoritmo |
| Placa | `jtag_server.tcl` y DE10-Standard | Sistema completo con el firmware real y tiempos reales de vJTAG | El tiempo de ejecución del CPU por separado: el host sondea con resolución de décimas de segundo |

La validación compara contra NumPy: `np.bincount(pixeles, minlength=256)` con `sum(hist) == 16384`, y la salida `255 si P ≥ TH, 0 si no`.

### 8.4 Casos

| # | Configuración | Resultado esperado |
|---|---|---|
| H1 | Normal (`TH = 128`) | `PASS`, código de salida 0 |
| H2 | `mock --run-time 60`, `--max-wait 5` | `resultado: hang`, código 1 |
| H3 | `TH = 0` y `TH = 255` | `PASS` en ambos extremos; con `TH = 255` solo los píxeles de valor 255 quedan blancos |
| H4 | `--firmware firmware.hex` (formato con `@`) | Error de validación antes de conectarse |
| H5 | `consola.py`: `image test.jpeg` con `firmware normal` y con `firmware sin_hist` | `Imagen CORRECTA` en ambos; con `sin_hist` solo se valida la imagen de salida (`--sin-histograma`) |

---

## 9. Paso a paso y displays HEX (AC 4, AC 8, AC 12)

| Prueba | Qué comprueba |
|---|---|
| `step_clock` (15) | Sin pulsos no hay flancos de `cpu_clk`; una pulsación, corta o sostenida, produce un flanco; N pulsaciones producen N flancos, también consecutivas; ancho del pulso y latencia del sincronizador; modo automático a 50 MHz; el CPU se congela, avanza con pulsaciones y termina correctamente al volver al modo automático; sin `start` el PC no se mueve; `dbg_pc` y `dbg_state` siguen al CPU; el host lee y escribe con el CPU detenido sin hacerlo avanzar; cada pulsación cambia el estado de la FSM; un programa completo termina solo con pulsaciones; cambios de modo durante la ejecución; soft reset y `start` en paso a paso |
| `hex_view` (4) | Con `SW[1] = 0` pasa el registro HEX intacto; con `SW[1] = 1` muestra `estado * 10000 + PC` en decimal; ignora los bits altos del PC; el mayor valor cabe en los seis dígitos |
| `hex_display` (5) | Conversión de binario a decimal y a siete segmentos |
| SignalTap en placa | Capturas a 50 MHz del arranque, un acceso a datos, el fin por `done`, el avance por pulsación y un acceso del host con el CPU detenido (`results.md`, sección 9.4) |
| Paso a paso en placa | Lecturas del host con el CPU detenido y escritura del primer píxel en la pulsación prevista (`results.md`, sección 9.5) |

---

## 10. Matriz de cobertura de AC

| AC | Descripción | Verificación |
|---|---|---|
| AC 1 | 28 instrucciones RV32I | `rv32i_prof` (29/29) |
| AC 2 | `lui` para direcciones base | `rv32i_cpu` y E2E (el firmware carga las bases con `lui`) |
| AC 3 | Multiciclo Harvard con `ready/valid` | `bus_arbiter`, `control_unit` y E2E con stalls |
| AC 4 | Paso a paso | `step_clock`, `hex_view`, SignalTap y prueba en placa |
| AC 5 | IMEM de solo lectura para el CPU | `mmio_router` (escritura WI, lectura por datos RAZ, fetch permitido) |
| AC 6 | Partición de memoria | `mmio_router` (7 regiones) |
| AC 7 | CTRL, STATUS y THRESHOLD | `test_e2e_restart` |
| AC 8 | Firmware de tres etapas y HEX | `firmware.s`, E2E y `hex_display` |
| AC 9 | Script Python | `run_system.py` con el mock (H1 a H4) y en placa; `consola.py` (H5) |
| AC 10 | Plan de pruebas y escenarios Questa y Cocotb | Este documento |
| AC 11 | E2E con imagen reducida | E2E en Cocotb (5 pruebas) y `tb_system_top` en Questa |
| AC 12 | SignalTap | `sprint4/quartus/top_level.stp` y capturas (`results.md`, sección 9.4) |
| AC 13 | Atributos DI y HI | `evidencia_atributos.md` y `timing/camino_critico.txt` |

---

## 11. Comandos de referencia

```bash
# Todo, igual que el CI
make -C sprint4/tests/cocotb

# Solo el E2E
make -C sprint4/tests/cocotb e2e

# Testbench del docente sobre las fuentes del equipo
make -C sprint4/tests/cocotb rv32i_prof

# Traza del testbench del docente
make -C sprint4/tests/cocotb rv32i_prof VERILATOR_TRACE=1

# Validación por mutación (opcional)
make -C sprint4/tests/cocotb mutation

# Firmware (regenera los .hex de firmware y firmware_sin_hist)
make -C sprint4/firmware
```

---

## 12. Referencias

[1] Patterson y Hennessy, *Computer Organization and Design: RISC-V Edition*, 2017.

[2] Harris y Harris, *Digital Design and Computer Architecture: RISC-V Edition*, 2021.

[3] 24x7fpga, *Valid-Ready Protocol*, 2024.
