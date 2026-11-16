# Plan de Pruebas: Sprint 4 (Avance 2)

**Proyecto:** Microcontrolador RV32I para Cálculo de Histograma y Binarización
**Curso:** CE-3201 Taller de Diseño Digital
**Equipo:** Grupo 1
**Avance:** 2 (CPU RV32I + Firmware + E2E)
**Fecha:** Noviembre 2026

---

## 1. Alcance

Este plan cubre la verificación del **Avance 2**:

| Componente | Cobertura |
|---|---|
| Firmware RV32I (3 etapas: HIST-limpieza, HIST-conteo, binarización) | Unit + E2E |
| Módulos RTL reutilizados del Sprint 1/2/3 | Regresión |
| Nuevos módulos de integración (`system_top`, `control_regs`, `mmio_router` extendido) | Unit + E2E |
| Fix crítico en `datapath.sv` (latch de `dmem_rdata`) | Verificado por E2E |
| Integración completa CPU + Árbitro + Router + 4×RAM M10K + ctrl_regs | E2E (AC 11) |
| Pérdida de instrucciones bajo stall en bus de datos | E2E (AC 11) |
| Script host (`run_system.py`) y protocolo vJTAG | Mock del servidor TCL (local) |

**Fuera de alcance del Avance 2 :**
- Síntesis en Quartus, validación física, SignalTap (Avance 3)
- Integración con vJTAG real (Avance 3)
- Ejecución del script host contra la tarjeta real (Avance 3); en este avance se valida contra un mock

---

## 2. Estrategia de Pruebas

### 2.1 Pirámide de Verificación

```
┌─────────────────────┐
│ E2E (cocotb)        │  <- AC 11: 2 tests
│ sistema completo    │
└─────────────────────┘
┌─────────────────────────┐
│ Integración (cocotb)    │  <- 6 módulos:
│ alu, bus_arbiter,       │     alu, bus_arbiter, control_unit,
│ control_unit,           │     mmio_router, ram_m10k, rv32i_cpu
│ mmio_router, ram_m10k,  │
│ rv32i_cpu               │
└─────────────────────────┘
┌─────────────────────────────────┐
│ Testbench docente (cocotb)      │  <- 29/29 (28 instr. + ilegal)
│ rv32i_prof/                     │
└─────────────────────────────────┘
```

### 2.2 Herramientas

| Herramienta | Uso |
|---|---|
| **Verilator 5.051 (rev `490bd38`)** | Lint `-Wall` y simulación RTL (backend cocotb) |
| **cocotb 2.0.1** | Framework de testbench en Python |
| **Icarus Verilog 12.0** | Simulador de las suites `alu`, `control_unit` y `rv32i_cpu` |
| **numpy 2.5.4** | Ground truth para comparación matemática (histograma, binarización) |
| **pytest 9.1.1 + pytest-html 4.2.0** | Dashboard de cobertura del testbench del docente |
| **ModelSim-Intel FPGA Starter 2020.1** | Testbench de sistema en `tests/sv/` (colisiones host/CPU, formas de onda) |
| **riscv64-unknown-elf-gcc** | Toolchain del firmware |

Las versiones del contenedor están fijadas en el `Dockerfile` y listadas en el `README.md`.

### 2.3 Metodología

1. **TDHD** (Test-Driven Hardware Development): tests escritos antes o junto con el RTL.
2. **Verificación funcional**: cada test compara contra el comportamiento esperado calculado independientemente (nunca contra el output del DUT).
3. **Ground truth externo**: para el E2E, `numpy.bincount` y comparación con numpy generan el resultado esperado. No se usa el RTL para auto-verificarse.
4. **Reproducibilidad**: semilla fija (`SEED=42`) en `img_gen.py`, con lo que se obtiene la misma imagen de prueba en cada corrida.

---

## 3. Tests Unitarios / Integración (por módulo)

Cada módulo del RTL del Sprint 4 (más los reutilizados de Sprint 1/2/3) tiene su propio directorio cocotb en `sprint4/tests/cocotb/<modulo>/`.

| Módulo | Directorio | Tests | Cobertura |
|---|---|---|---|
| ALU | `tests/cocotb/alu/` | `test_alu.py` | 10 operaciones, flags Zero/Neg/Carry/Ovf |
| Bus Arbiter | `tests/cocotb/bus_arbiter/` | `test_bus_arbiter.py` | Prioridad VJTAG > DATA > FETCH, lock de grant |
| Control Unit | `tests/cocotb/control_unit/` | `test_control_unit.py` | Transiciones FSM para los 8 opcodes |
| MMIO Router | `tests/cocotb/mmio_router/` | `test_mmio_router.py` | Decodificación de las 7 regiones, permisos RO/RW por manager, WI/RAZ (incluye IMEM leída por el bus de datos y los huecos 0x50008 / 0x50014) |
| RAM M10K | `tests/cocotb/ram_m10k/` | `test_ram_m10k.py` | Read/write protocol, latencia ready/valid, `$readmemh` |
| RV32I CPU | `tests/cocotb/rv32i_cpu/` | `test_rv32i_cpu.py` | Smoke del CPU propio (`addi` + `sw`) y stall en el bus de instrucciones |

**Ejecución:**

```bash
cd sprint4/tests
make                     # todos los módulos + testbench docente + E2E (igual que el CI)
make e2e                 # solo E2E
make rv32i_prof          # solo testbench docente
```

**Criterio de PASS:** todos los tests del módulo retornan PASS sin `$error` ni `$fatal` en el log.

---

## 4. Tests de Sistema E2E (AC 11)

### 4.1 Estructura del Testbench

```
tests/cocotb/e2e/
├── tb_top.sv          # Wrapper: instancia system_top + accessors de memoria
├── test_e2e.py        # 3 tests cocotb (basic, stalls, restart)
├── img_gen.py         # Genera img_reduced.hex + img_expected.json
├── img_reduced.hex    # 64 palabras (1 píxel/palabra), generado por make
├── img_expected.json  # Ground truth (histograma + binarización), generado por make
└── Makefile
```

**Configuración del test:**
- Imagen: 64 píxeles (vs. 16384 de producción, lo que reduce el tiempo de simulación 256 veces)
- THRESHOLD: 128
- IMG_SIZE: 64 (extensión del grupo; el mismo firmware procesa 16384 en la placa)
- Firmware: `firmware_pure.hex` (formato `$readmemh`)

### 4.2 Test 1: `test_e2e_basic` (flujo completo sin stalls)

**Escenario:**
1. Reset
2. `host_write` de IMG_SIZE=64 y THRESHOLD=128
3. `host_write` de CTRL.start=1
4. Esperar `done_flag=1` (máx. 200 000 ciclos)
5. Comparar HIST[0..255] contra `numpy.bincount(img, minlength=256)`
6. Comparar IMG_OUT[0..63] contra `(img >= 128) * 255`

**Verifica:**
- El firmware bootea y ejecuta las 3 etapas
- Histograma exacto
- Binarización exacta
- STATUS.done se escribe correctamente
- `cpu_run` baja a 0 al terminar

**Criterio de PASS:** 0 discrepancias en HIST e IMG_OUT.

### 4.3 Test 2: `test_e2e_with_stalls` (AC 11)

**Escenario:** igual que el Test 1, pero con un generador de stalls en `stall_inject`:
- Cada 5 ciclos: `stall_inject=1` durante 2 ciclos (periodo de 7 ciclos)
- El stall fuerza `ready=0` cuando el bus lo tiene el CPU, tanto en FETCH como en DATA; el host vJTAG nunca recibe stall
- Fuerza al árbitro a mantener locked/owner y al CPU a congelar `addr`, `wdata` y `we` en ambos buses

**Verifica:**
- No hay pérdida de instrucciones: el PC no retrocede y la secuencia retirada es coherente
- Histograma y binarización exactos (mismos valores que el Test 1)
- El firmware llega a done a pesar de los stalls
- Overhead de ciclos esperado (~5-10% más que sin stalls)

**Criterio de PASS:** 0 discrepancias matemáticas + `done_flag=1` + `cycles < 400 000`.

### 4.3.1 Test 3: `test_e2e_restart` (AC 7)

**Escenario:**
1. Primera ejecución completa con THRESHOLD=128 y verificación exacta.
2. El host cambia THRESHOLD a 64 y vuelve a dar `start`.
3. Inmediatamente después del `start`: `done_flag=0` y `busy_flag=1`.
4. A mitad de la segunda ejecución el host escribe `start` otra vez.
5. Se espera `done_flag=1` y se verifica el histograma y la binarización con el nuevo umbral.

**Verifica:**
- `start` reinicia el PC en `0x0000_0000`: sin ese reinicio el CPU seguiría en el bucle final del firmware y nunca volvería a escribir `done`.
- `start` limpia `STATUS.done` y pone `busy=1`.
- `start` con `busy=1` se ignora: si reiniciara el CPU, la segunda ejecución tardaría claramente más que la primera.

**Criterio de PASS:** resultados exactos con el nuevo umbral y duración de la segunda ejecución menor a la primera + 100 ciclos.

### 4.4 Criterios de falla comunes

| Falla | Mensaje esperado | Diagnóstico |
|---|---|---|
| Timeout (done_flag=0) | `timeout: done_flag no subió en 200k ciclos` | Bug en FSM, CPU atascado, o `.hex` no cargado |
| Discrepancia en HIST | `HIST[i] = X, esperado Y` | Bug en firmware (fórmula mal) o RTL (ALU/regfile) |
| Discrepancia en IMG_OUT | `IMG_OUT[i] = X, esperado Y` | Bug en firmware o comparación `<` |
| `illegal_instruction=1` | (no se captura como excepción, se verifica en log) | auipc/opcode inválido en firmware |

---

## 5. Testbench oficial del docente (29/29)

**Ubicación:** `sprint4/tests/rv32i_prof/` (proporcionado por el docente, sin modificar).

**Adaptación:** por defecto el testbench compila su CPU de referencia (`sv/mock_cpu/mock_rv32i_cpu.sv`). El target `rv32i_prof` de `tests/cocotb/Makefile` le pasa `VERILOG_SOURCES` con nuestras fuentes (`alu_types_pkg`, `cpu_pkg`, `register_nb`, `regfile_32`, `alu`, `control_unit`, `datapath`, `rv32i_cpu`), así que el DUT es nuestro `rv32i_cpu`. El target forma parte de `make all` y por lo tanto del CI.

**Ejecución:**

```bash
make -C sprint4/tests/cocotb rv32i_prof
```

**Criterio de PASS:** 29/29 tests y 29/29 bins de cobertura en `results/dashboard_cpu.html`.

**Estado actual:** 29/29 PASS (ver `results.md`, sección 2).

---

## 5.1 Testbench de sistema en Questa (`tests/sv/tb_system_top.sv`)

**Qué valida Questa y qué Cocotb.** Cocotb cubre cada módulo aislado, las 28 instrucciones (testbench del docente) y la exactitud matemática del E2E. Questa cubre los escenarios de interacción entre managers del sistema completo, que dependen del orden ciclo a ciclo en el bus y se revisan mejor sobre formas de onda (`system_top.wlf` + `wave_system_top.do`):

| Escenario | Por qué en Questa |
|---|---|
| El host lee STATUS en un bucle mientras el firmware corre | Colisión real vJTAG contra CPU en el árbitro (prioridad y lock) |
| El host escribe IMEM con el CPU corriendo | Protección de la memoria de instrucciones durante la ejecución |
| El host escribe IMG_OUT | RO para el host (WI) |
| Lectura de 0x50008 | Dirección no mapeada (RAZ) |
| Segunda ejecución con otro umbral y stalls en ambos buses | Reinicio con start y retención de instrucciones bajo stall |
| `illegal_instruction` durante todo el test | El firmware no ejecuta nada fuera de las 28 instrucciones |

La imagen (256 píxeles) la carga el host por el bus, igual que lo hará el script de Python. El testbench calcula el histograma y la binarización esperados y los compara con lo que lee el host de HIST e IMG_OUT.

**Ejecución (Windows, fuera del devcontainer):**

```powershell
cd sprint4\tests\sv
vsim -c -do run_questa.do -l transcript.log       # simulación (equivale a make simulate_questa)
python parse_logs.py transcript.log               # genera questa_test_summary.log
vsim -view system_top.wlf -do wave_system_top.do  # formas de onda para capturas
```

`parse_logs.py` escribe `questa_test_summary.log` con la versión del simulador, el commit y un hash (`SOURCES_SHA256`) de RTL, testbench y firmware. El gatekeeper recalcula el hash: si alguna fuente cambió sin volver a correr Questa, el PR falla.

## 5.2 Lint

`make -C sprint4/tests/cocotb lint` corre `verilator --lint-only -Wall` sobre todo el RTL del sistema. Es el primer target de `make all`, así que cualquier advertencia detiene la regresión local y el CI.

---

## 6. Host Python y Comunicación Host–FPGA (AC 9)

### 6.1 Flujo de comunicación

El host (`sprint4/scripts/run_system.py`) se comunica con la FPGA a través del servidor TCL (`jtag_server.tcl`, puerto TCP 2540), que traduce cada comando a desplazamientos JTAG hacia `vjtag_interface` → `vjtag_bus_bridge` → árbitro (manager vJTAG, prioridad más alta) → router.

```mermaid
sequenceDiagram
    participant H as run_system.py
    participant S as jtag_server.tcl (o mock)
    participant F as FPGA (vJTAG → bus)

    H->>S: READ STATUS
    alt busy = 1
        H->>S: WRITE CTRL = 2 (soft reset)
    end
    loop 38 instrucciones
        H->>S: WRITE 0x00000 + 4i ← firmware[i]
    end
    H->>S: READ muestras (verificación)
    loop 16384 píxeles
        H->>S: WRITE 0x10000 + 4i ← pixel[i]
    end
    H->>S: WRITE IMG_SIZE, THRESHOLD, TIMER_LIMIT
    H->>S: READ (verificación de configuración)
    H->>S: WRITE CTRL = 1 (START)
    S->>F: el CPU ejecuta el firmware
    loop cada 100 ms
        H->>S: READ STATUS (done / timeout)
    end
    H->>S: READ 256 × HIST (0x30000)
    H->>S: READ 16384 × IMG_OUT (0x20000)
    H->>H: validar contra NumPy y graficar
```

Protocolo del servidor TCL (una línea por comando, direcciones y datos en binario de 32 bits):
- `WRITE <addr> <data>`: sin respuesta.
- `READ <addr>`: responde 8 dígitos hex y `\n`.

### 6.2 Contrato host–hardware

| Dirección | Registro | Uso del host | Observación |
|---|---|---|---|
| `0x00000` | RAM instrucciones | Carga `firmware_pure.hex` (una palabra por línea, contigua desde 0) | El router ignora la escritura si `busy = 1` (AC5): el host verifica STATUS y aplica soft reset antes de cargar |
| `0x10000` | Imagen entrada | Carga 16384 píxeles (1 por palabra) | Verificación por muestreo (primera, media, última) |
| `0x20000` | Imagen salida | Descarga 16384 palabras | RO para el host |
| `0x30000` | Histograma | Descarga 256 contadores | RO para el host |
| `0x40000` | LEDR | Resultado visible: `0x3FF` = PASS, `0x201` = FAIL | — |
| `0x50000` | CTRL | `1` = START, `2` = soft reset | — |
| `0x50004` | STATUS | Polling: bit 0 busy, bit 1 done, bit 2 timeout | — |
| `0x50008` | TIMER_LIMIT | Por defecto 50 000 000 ciclos (1 s) | Con el valor de reset (0) el timeout saltaría de inmediato |
| `0x5000C` | THRESHOLD | Umbral 0–255 | — |
| `0x50010` | IMG_SIZE | 16384 | Obligatorio: con 0 el firmware procesa un solo píxel |
| `0xFFFFFFF0` | Estado del puente | Se revisa `overrun` después de la carga | Lo intercepta `vjtag_bus_bridge`; no llega al bus |

Los registros de configuración se releen antes de START, para detectar una escritura perdida antes de ejecutar.

### 6.3 Estrategia de prueba

| Nivel | Herramienta | Valida | No valida |
|---|---|---|---|
| Local (Avance 2) | `mock_jtag_server.py` | Protocolo TCP, carga y verificación, permisos (mismas reglas que el router), polling, timeout, descarga, validación y gráficas | El firmware real ni el hardware: el mock usa un modelo en Python del algoritmo |
| Tarjeta (Avance 3) | `jtag_server.tcl` + DE10-Standard | Sistema completo, tiempos reales de vJTAG y del CPU | — |

El mock reproduce el mapa MMIO y los permisos de `mmio_router` (escrituras no permitidas: WI, con aviso en consola; no mapeadas: RAZ) y el estado del puente. Al recibir START simula el tiempo de ejecución (`--run-time`) antes de marcar `done`, para ejercitar el polling. El firmware real se verifica aparte con la prueba E2E (sección 4).

La validación compara contra un modelo de referencia en NumPy:
- Histograma: `np.bincount(pixeles, minlength=256)` y `sum(hist) == 16384`.
- Salida: `255 si P ≥ TH, 0 si no`.

### 6.4 Casos de prueba del host

| # | Configuración | Resultado esperado |
|---|---|---|
| H1 | Normal (TH = 128) | `PASS`, código de salida 0 |
| H2 | `mock --timeout` | `resultado: timeout`; gráfica marcada "TIMEOUT" |
| H3 | `mock --run-time 60`, `--max-wait 5` | `resultado: hang`, código 1 (límite del script, independiente de TIMER_LIMIT) |
| H4 | TH = 0 y TH = 255 | `PASS` en ambos extremos; con TH = 255 solo los píxeles de valor 255 quedan blancos |
| H5 | `--firmware firmware.hex` (formato con `@`) | Error de validación antes de conectarse |

## 7. Matriz de Cobertura de AC (Avance 2)

| AC | Descripción | Test |
|---|---|---|
| AC 1 | 28 instrucciones RV32I | `rv32i_prof/` (29/29) |
| AC 2 | `lui` para direcciones base | `rv32i_cpu` + E2E (el firmware usa `li 0x10000`, etc.) |
| AC 3 | Arquitectura Harvard multiciclo | `bus_arbiter` + E2E (2 buses físicos) |
| AC 4 | Modo step-by-step | (Avance 3, SW[0]) |
| AC 5 | IMEM RO para CPU | `mmio_router` (escritura WI y lectura por datos RAZ; fetch permitido) |
| AC 6 | Partición de memoria | `mmio_router` (7 regiones) |
| AC 7 | CTRL/STATUS/THRESHOLD: start reinicia el PC, limpia done, se ignora con busy=1 | E2E (`test_e2e_restart`) |
| AC 8 | Firmware de 3 etapas + HEX | `firmware.s` + E2E |
| AC 9 | Script Python (host) | `run_system.py` + `mock_jtag_server.py` (casos H1–H5); en placa en el Avance 3 |
| AC 10 | Plan de pruebas unitarias + sistema; escenarios Questa vs Cocotb | este documento (secciones 3 a 5.1) |
| AC 11 | E2E: imagen reducida + no pérdida + exactitud | E2E cocotb (3 tests) + `tb_system_top` (Questa) |
| AC 12 | SignalTap | (Avance 3) |
| AC 13 | Atributos DI/HI | (Avance 3, `evidencia_atributos.md`) |

---

## 8. Riesgos y Mitigaciones

| Riesgo | Impacto | Mitigación |
|---|---|---|
| Cambio en el CPU rompe 29/29 | Alto | El testbench docente corre en cada `make` y en el CI |
| `firmware_pure.hex` desactualizado | Medio | `make` en `firmware/` regenera ambos `.hex` |
| Stalls muy agresivos enmascaran bugs | Bajo | Test 1 (sin stalls) y Test 2 (con stalls) deben dar el mismo resultado |
| `numpy.bincount` no disponible en CI | Bajo | Instalar con `pip install numpy` en el workflow |
| Host carga firmware con el CPU ocupado (escritura ignorada en silencio) | Alto | `ensure_idle()`: lee STATUS y aplica soft reset antes de cargar |
| IMG_SIZE o TIMER_LIMIT sin configurar | Alto | Escritura y relectura obligatoria antes de START |
| Pérdida de comandos en el puente vJTAG a alta velocidad | Medio | Lectura del estado del puente (`overrun`) tras la carga; parámetro `--delay` |
| Mock diverge del hardware | Medio | El mock replica los permisos del router; la validación final es en placa (Avance 3) |
---

## 9. Comandos de Referencia

```bash
# Todos los tests cocotb
cd sprint4/tests
make

# Solo E2E
make e2e

# E2E directo
cd sprint4/tests/cocotb/e2e
make sim

# Firmware (regenera .hex y _pure.hex)
cd sprint4/firmware
make

# Testbench docente 29/29 sobre nuestro CPU
cd sprint4/tests
make rv32i_prof
```

---

## 10. Referencias

[1] Patterson & Hennessy, *Computer Organization and Design: RISC-V Edition*, 2017.

[2] Harris & Harris, *Digital Design and Computer Architecture: RISC-V Edition*, 2021.

[6] 24x7fpga, *Valid-Ready Protocol*, 2024.

PDF del Proyecto Final CE-3201, Sprint 4, AC 10 y AC 11.
