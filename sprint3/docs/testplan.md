# Plan de pruebas — CE 3201 Sprint 3

---

## 1. Objetivos

Validar el Sprint 3 con dos niveles de prueba:

- **Unitarias en cocotb (Verilator):** cada módulo por separado.
- **Integración en Questa (do-files + `.wlf`):** escenarios de sistema y casos críticos.

Escenarios explícitos: **backpressure**, **expiración de TIMER_LIMIT**, **RAZ/WI** en direcciones no mapeadas, **pérdida de comandos vJTAG** y **procesamiento completo de 16384 píxeles**.

---

## 2. Herramientas

| Herramienta | Uso |
|-------------|-----|
| cocotb 2.0.1 + Verilator 5.051 | Pruebas unitarias |
| Questa Intel FPGA Edition 2020.1 | Testbenches SV con `.wlf` |
| `parse_logs.py` | Resumen del `transcript.log` de Questa |
| Quartus Prime (TimeQuest) | Síntesis, timing y reportes de recursos |
| SignalTap | Captura de señales en hardware a 50 MHz |

---

## 3. Pruebas cocotb — módulos individuales

| # | Módulo | Test | AC |
|---|--------|------|----|
| 1 | `bus_arbiter` | `test_vjtag_alone` | AC 1 |
| 2 | `bus_arbiter` | `test_fsm_alone` | AC 1 |
| 3 | `bus_arbiter` | `test_priority_vjtag` | AC 2 |
| 4 | `bus_arbiter` | `test_backpressure` | AC 1 |
| 5 | `bus_arbiter` | `test_fsm_block` | AC 8 |
| 6 | `bus_arbiter` | `test_fsm_locked` | AC 2 |
| 7 | `ram_128kb` | `test_write_read_a` | AC 3 |
| 8 | `ram_128kb` | `test_port_b_write` | AC 3 |
| 9 | `register_nb` | `test_reset` | AC 4 |
| 10 | `register_nb` | `test_write` | AC 4 |
| 11 | `register_nb` | `test_hold` | AC 4 |
| 12 | `regfile_32` | `test_x0_zero` | AC 4 |
| 13 | `regfile_32` | `test_write_read` | AC 4 |
| 14 | `regfile_32` | `test_mmio_read` | AC 4 |
| 15 | `regfile_32` | `test_fsm_write_read` | AC 4 |
| 16 | `regfile_32` | `test_fsm_write_does_not_touch_other_regs` | AC 4 |
| 17 | `regfile_32` | `test_mmio_write_stalls_during_fsm_write` | AC 1, AC 4 |
| 18 | `regfile_32` | `test_mmio_read_not_stalled_by_fsm` | AC 4 |
| 19 | `hw_timer` | `test_reset` | AC 8 |
| 20 | `hw_timer` | `test_count` | AC 8 |
| 21 | `hw_timer` | `test_timeout` | AC 8 |
| 22 | `hw_timer` | `test_sticky` | AC 8 |
| 23 | `hw_timer` | `test_clear_start` | AC 8 |
| 24 | `hw_timer` | `test_clear_soft_reset` | AC 8 |
| 25 | `mmio_router` | `test_ram_range` | AC 6 |
| 26 | `mmio_router` | `test_regfile_range` | AC 6 |
| 27 | `mmio_router` | `test_ledr_hex` | AC 6 |
| 28 | `mmio_router` | `test_ctrl_range` | AC 6 |
| 29 | `mmio_router` | `test_raz` | AC 7 |
| 30 | `mmio_router` | `test_wi` | AC 7 |
| 31 | `mmio_router` | `test_boundaries` | AC 6 |
| 32 | `control_regs` | `test_timer_limit_rw` | AC 5 |
| 33 | `control_regs` | `test_threshold_rw` | AC 5 |
| 34 | `control_regs` | `test_start_pulse` | AC 5 |
| 35 | `control_regs` | `test_soft_reset_pulse` | AC 5 |
| 36 | `control_regs` | `test_status_busy` | AC 5 |
| 37 | `control_regs` | `test_done_sticky` | AC 5 |
| 38 | `control_regs` | `test_timeout_sticky` | AC 5 |
| 39 | `control_regs` | `test_start_clears_sticky` | AC 5 |
| 40 | `custom_logic` | `test_idle_until_start` | AC 9 |
| 41 | `custom_logic` | `test_threshold_written_to_x4` | AC 9 |
| 42 | `custom_logic` | `test_pixel_written_to_x3` | AC 9 |
| 43 | `custom_logic` | `test_alu_above_threshold` | AC 9 |
| 44 | `custom_logic` | `test_alu_below_threshold` | AC 9 |
| 45 | `custom_logic` | `test_pixel_count_written_to_x5` | AC 9 |
| 46 | `custom_logic` | `test_timeout_aborts` | AC 8 |
| 47 | `led_hex_driver` | `test_reset` | AC 6 |
| 48 | `led_hex_driver` | `test_ledr_write` | AC 6 |
| 49 | `led_hex_driver` | `test_hex_write` | AC 6 |
| 50 | `led_hex_driver` | `test_no_write_without_valid` | AC 6 |

**Total cocotb:** 50 tests, 9 módulos. Los tests 15–18 de `regfile_32` se agregaron para el conflicto entre escrituras de la FSM y del host.

---

## 4. Pruebas Questa — testbenches integrados

| # | Testbench | Escenario | AC |
|---|-----------|-----------|----|
| 1 | `tb_bus_arbiter` | vJTAG solo, FSM solo, prioridad, backpressure, `fsm_block`, `fsm_locked` | AC 1, AC 2, AC 8 |
| 2 | `tb_hw_timer` | Reset, conteo con busy, expiración de TIMER_LIMIT, sticky, `start` y `soft_reset` | AC 8 |
| 3 | `tb_custom_logic` | Idle hasta start, binarización, timeout aborta | AC 8, AC 9 |
| 4 | `tb_top_level` | Integración de 4 píxeles (smoke test de integración) | AC 9 |
| 5 | `tb_vjtag_bus_bridge` | Escritura, stall con dato estable, cola de un espacio, overrun sticky, lectura, estado del puente | AC 1, AC 2 |
| 6 | `tb_top_level_16k` | 16384 píxeles binarizados, bit `done` de STATUS, sin timeout, FSM en IDLE, entrada sin alterar | AC 9 |

**Total Questa:** 91 tests en 6 testbenches (22 + 11 + 25 + 4 + 22 + 7).

**Nota:** los escenarios RAZ/WI se verifican en cocotb (`mmio_router.test_raz` y `test_wi`). Questa no los repite porque son combinacionales y ya tienen cobertura unitaria completa.

---

## 5. Escenarios exigidos

### 5.1 Backpressure
- **cocotb:** `bus_arbiter.test_backpressure` y `regfile_32.test_mmio_write_stalls_during_fsm_write`.
- **Questa:** `tb_bus_arbiter` (backpressure) y `tb_vjtag_bus_bridge` (dato estable bajo stall).

### 5.2 Expiración del temporizador
- **cocotb:** `hw_timer.test_timeout` y `custom_logic.test_timeout_aborts`.
- **Questa:** `tb_hw_timer` (expiración paso a paso) y `tb_custom_logic` (timeout durante una transacción en curso).

### 5.3 RAZ / WI
- **cocotb:** `mmio_router.test_raz` y `test_wi`.

### 5.4 Pérdida de comandos vJTAG
- **Questa:** `tb_vjtag_bus_bridge` T4 y T4b. Dos comandos (uno en vuelo y uno en cola) se escriben sin pérdida. Un tercero con la cola llena activa `overrun`.
- **Questa:** `tb_vjtag_bus_bridge` T7. El estado de la cola se lee correctamente con el bus ocupado y libre.

### 5.5 Procesamiento completo
- **Questa:** `tb_top_level_16k`. Procesa 16384 píxeles, verifica la binarización de cada uno y el bit `done`.

---

## 6. Trazabilidad AC ↔ pruebas

| AC | Descripción | cocotb | Questa |
|----|-------------|--------|--------|
| AC 1 | Backpressure y stall | `bus_arbiter.test_backpressure`, `regfile_32.test_mmio_write_stalls_during_fsm_write` | `tb_bus_arbiter`, `tb_vjtag_bus_bridge` |
| AC 2 | Prioridad fija y sin pérdida | `bus_arbiter.test_priority_vjtag` | `tb_bus_arbiter`, `tb_vjtag_bus_bridge` (T4, T4b) |
| AC 3 | RAM 128 KB | `ram_128kb.*` | — |
| AC 4 | Banco RISC-V | `regfile_32.*`, `register_nb.*` | — |
| AC 5 | CTRL/STATUS/TIMER/THRESHOLD | `control_regs.*` | — |
| AC 6 | Decodificador MMIO | `mmio_router.test_boundaries` | — |
| AC 7 | RAZ / WI | `mmio_router.test_raz`, `test_wi` | — |
| AC 8 | Temporizador y timeout | `hw_timer.*`, `custom_logic.test_timeout_aborts` | `tb_hw_timer`, `tb_custom_logic` |
| AC 9 | Binarización y 16384 px | `custom_logic.*` | `tb_custom_logic`, `tb_top_level_16k` |

---

## 7. Ejecución

### cocotb
```bash
cd sprint3/tests/cocotb
make all
```

### Questa
```powershell
cd sprint3\tests\sv
vsim -c -do run_questa.do | Tee-Object -FilePath transcript.log
python3 parse_logs.py transcript.log
```

`parse_logs.py` valida:
- Que se ejecutaron 6 testbenches.
- Que hay 6 marcas `ALL_TESTS_PASSED`.
- Que el log se lee correctamente en UTF-16 (con BOM, como lo genera PowerShell) o en UTF-8.

---

## 8. Criterios de aceptación

| Criterio | Umbral | Estado |
|----------|--------|--------|
| Errores de compilación (Questa) | 0 | Cumple |
| Tests cocotb pasados | 50/50 | Cumple |
| Tests Questa pasados | 91/91 | Cumple |
| Testbenches Questa ejecutados | 6/6 | Cumple |
| Lint Verilator | 0 fallos | Pendiente de ejecutar |
| Cobertura de ACs | 9/9 | Cumple |
