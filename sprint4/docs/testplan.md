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

**Fuera de alcance del Avance 2 :**
- Síntesis en Quartus, validación física, SignalTap (Avance 3)
- Integración con vJTAG real (Avance 3)
- Script `run_image.py` adaptado 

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

## 6. Matriz de Cobertura de AC (Avance 2)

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
| AC 9 | Script Python (host) |   |
| AC 10 | Plan de pruebas unitarias + sistema | este documento |
| AC 11 | E2E: imagen reducida + no pérdida + exactitud | E2E (2 tests) |
| AC 12 | SignalTap | (Avance 3) |
| AC 13 | Atributos DI/HI | (Avance 3, `evidencia_atributos.md`) |

---

## 7. Riesgos y Mitigaciones

| Riesgo | Impacto | Mitigación |
|---|---|---|
| Cambio en `datapath.sv` rompe 29/29 | Alto | Correr regresión Sprint 1/2 antes del commit final |
| `firmware_pure.hex` desactualizado | Medio | `make` en `firmware/` regenera ambos `.hex` |
| Stalls muy agresivos enmascaran bugs | Bajo | Test 1 (sin stalls) y Test 2 (con stalls) deben dar el mismo resultado |
| `numpy.bincount` no disponible en CI | Bajo | Instalar con `pip install numpy` en el workflow |

---

## 8. Comandos de Referencia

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
```

---

## 9. Referencias

[1] Patterson & Hennessy, *Computer Organization and Design: RISC-V Edition*, 2017.

[2] Harris & Harris, *Digital Design and Computer Architecture: RISC-V Edition*, 2021.

[6] 24x7fpga, *Valid-Ready Protocol*, 2024.

PDF del Proyecto Final CE-3201, Sprint 4, AC 10 y AC 11.
