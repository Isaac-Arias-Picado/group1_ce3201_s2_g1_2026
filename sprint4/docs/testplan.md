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
│ Unitarios docente (cocotb)      │  <- 29/29 (Sprint 1/2)
│ rv32i_prof/                     │
└─────────────────────────────────┘
```

### 2.2 Herramientas

| Herramienta | Uso |
|---|---|
| **Verilator 5.051** | Simulación RTL (backend cocotb) |
| **cocotb 2.0.1** | Framework de testbench en Python |
| **iverilog** | Verificación rápida de sintaxis |
| **numpy** | Ground truth para comparación matemática (histograma, binarización) |
| **riscv64-unknown-elf-gcc** | Toolchain del firmware |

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
| MMIO Router | `tests/cocotb/mmio_router/` | `test_mmio_router.py` | Decodificación de las 7 regiones, permisos RO/RW, WI/RAZ |
| RAM M10K | `tests/cocotb/ram_m10k/` | `test_ram_m10k.py` | Read/write protocol, latencia ready/valid, `$readmemh` |
| RV32I CPU | `tests/cocotb/rv32i_cpu/` | `test_rv32i_cpu.py` | Decodificación y ejecución de instrucciones (mock CPU del docente) |

**Ejecución:**

```bash
cd sprint4/tests
make cocotb              # todos los módulos
make cocotb-e2e          # solo E2E
```

**Criterio de PASS:** todos los tests del módulo retornan PASS sin `$error` ni `$fatal` en el log.

---

## 4. Tests de Sistema E2E (AC 11)

### 4.1 Estructura del Testbench

```
tests/cocotb/e2e/
├── tb_top.sv          # Wrapper: instancia system_top + accessors de memoria
├── test_e2e.py        # 2 tests cocotb (basic + stalls)
├── img_gen.py         # Genera img_reduced.hex + img_expected.json
├── img_reduced.hex    # 64 palabras (1 píxel/palabra)
├── img_expected.json  # Ground truth (histograma + binarización)
└── Makefile
```

**Configuración del test:**
- Imagen: 64 píxeles (vs. 16384 de producción, lo que reduce el tiempo de simulación 256 veces)
- THRESHOLD: 128
- TIMER_LIMIT: 1 000 000 ciclos (holgado, no debería dispararse)
- Firmware: `firmware_pure.hex` (formato `$readmemh`)

### 4.2 Test 1: `test_e2e_basic` (flujo completo sin stalls)

**Escenario:**
1. Reset
2. `host_write` de IMG_SIZE=64, THRESHOLD=128, TIMER_LIMIT=1M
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
- Cada 5 ciclos: `stall_inject=1` durante 2 ciclos
- El stall se inyecta en `dmem_ready` cuando `bus_mgr_id == MGR_DATA`
- Fuerza al árbitro a mantener locked/owner=MGR_DATA y al bus de instrucciones a esperar

**Verifica:**
- No hay pérdida de instrucciones: el PC no retrocede y la secuencia retirada es coherente
- Histograma y binarización exactos (mismos valores que el Test 1)
- El firmware llega a done a pesar de los stalls
- Overhead de ciclos esperado (~5-10% más que sin stalls)

**Criterio de PASS:** 0 discrepancias matemáticas + `done_flag=1` + `cycles < 200 000`.

### 4.4 Criterios de falla comunes

| Falla | Mensaje esperado | Diagnóstico |
|---|---|---|
| Timeout (done_flag=0) | `timeout: done_flag no subió en 200k ciclos` | Bug en FSM, CPU atascado, o `.hex` no cargado |
| Discrepancia en HIST | `HIST[i] = X, esperado Y` | Bug en firmware (fórmula mal) o RTL (ALU/regfile) |
| Discrepancia en IMG_OUT | `IMG_OUT[i] = X, esperado Y` | Bug en firmware o comparación `<` |
| `illegal_instruction=1` | (no se captura como excepción, se verifica en log) | auipc/opcode inválido en firmware |

---

## 5. Regresión Sprint 1/2 (29/29 tests del docente)

**Ubicación:** `sprint4/tests/rv32i_prof/` (proporcionado por el docente).

**Motivo:** `datapath.sv` fue modificado en el Avance 2 con el fix del latch `dmem_rdata`. Hay que verificar que los 29/29 tests originales siguen pasando.

**Ejecución:**

```bash
cd sprint4/tests/rv32i_prof
make  
```

**Criterio de PASS:** 29/29.

**Estado actual:** pendiente (no bloqueante para el smoke test del Avance 2).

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
| AC 5 | IMEM RO para CPU | `mmio_router` (write ignorado) |
| AC 6 | Partición de memoria | `mmio_router` (7 regiones) |
| AC 7 | Registros CTRL/STATUS/THRESHOLD/IMG_SIZE | `control_regs` + E2E |
| AC 8 | Firmware de 3 etapas + HEX | `firmware.s` + E2E |
| AC 9 | Script Python (host) | `run_system.py` + `mock_jtag_server.py` (casos H1–H5); en placa en el Avance 3 |
| AC 10 | Plan de pruebas unitarias + sistema | este documento |
| AC 11 | E2E: imagen reducida + no pérdida + exactitud | E2E (2 tests) |
| AC 12 | SignalTap | (Avance 3) |
| AC 13 | Atributos DI/HI | (Avance 3, `evidencia_atributos.md`) |

---

## 8. Riesgos y Mitigaciones

| Riesgo | Impacto | Mitigación |
|---|---|---|
| Cambio en `datapath.sv` rompe 29/29 | Alto | Correr regresión Sprint 1/2 antes del commit final |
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

# Regresión 29/29
cd sprint4/tests/rv32i_prof
make

# Host contra el mock (desde sprint4/scripts/)
python mock_jtag_server.py                 # terminal 1
python run_system.py test.jpeg --save salida.png   # terminal 2

# Host contra la tarjeta (Avance 3)
quartus_stp -t jtag_server.tcl 32
python run_system.py test.jpeg --delay 0.01

```

---

## 10. Referencias

[1] Patterson & Hennessy, *Computer Organization and Design: RISC-V Edition*, 2017.

[2] Harris & Harris, *Digital Design and Computer Architecture: RISC-V Edition*, 2021.

[6] 24x7fpga, *Valid-Ready Protocol*, 2024.

PDF del Proyecto Final CE-3201, Sprint 4, AC 10 y AC 11.
