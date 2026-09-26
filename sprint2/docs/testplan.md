# Test Plan — Sprint 2

## 1. Estrategia General

Cada modulo se verifica primero de forma aislada mediante pruebas unitarias
en cocotb, y luego se verifica la integración completa en `top_level`. Probar
por separado permite ubicar un fallo en un módulo específico observando sus
señales internas ya que en la placa física solo se observan pronlemas externos
(LEDs/displays), que no indican en qué bloque se originó el problema.

La validación en hardware se hace después de que todas las
pruebas de simulación pasan, y cubre lo que la simulación no puede reproducir:
rebote y glitches mecánicos de botones y switches, y el mapeo real de pines.

## 2. Cobertura por Modulo

### 2.1 ALU
Validada en el Sprint 1: overflow sin falsos positivos/negativos en ADD/SUB,
retención del bit de signo en SRA. En este sprint se re-ejercita indirectamente
con `WIDTH=16` a través de las pruebas de `top_level`.

### 2.2 `input_fsm` — `tests/cocotb/input_fsm/`
| Prueba | Qué verifica |
|---|---|
| `test_reset_state` | Palabra, `word_ready` y contador en 0 tras reset |
| `test_full_assembly_sequence` | 4 nibbles (A,B,C,D) ensamblan `0xABCD` en orden MSB->LSB; `word_ready` solo tras el 4º |
| `test_ignores_pulses_outside_load_menu` | Pulsos fuera del menú `00` no alteran la palabra |
| `test_menu_switch_restarts_assembly` | Salir del menú a mitad de carga reinicia el ensamblaje sin arrastrar nibbles viejos |
| `test_done_state_is_stable` | En `DONE`, pulsos adicionales no alteran la palabra |
| `test_load_pulse_contract_single_cycle` | Documenta el contrato: `load_pulse` debe durar un ciclo (requiere `edge_detector`) |

### 2.3 `exec_fsm` — `tests/cocotb/exec_fsm/`
| Prueba | Qué verifica |
|---|---|
| `test_reset_state` | Arranca en `IDLE` sin escritura |
| `test_idle_outside_exec_menu` | Fuera del menú `11` no avanza ni escribe, en ningún modo |
| `test_continuous_mode_free_running` | En automático recorre `COMPUTE→WRITE→DONE` un estado por ciclo; `write_enable` pulsa solo en `WRITE` |
| `test_step_mode_holds_without_pulse` | En paso a paso, sin `step_pulse` no avanza |
| `test_step_mode_advances_one_state_per_pulse` | Cada pulso avanza exactamente un estado |
| `test_leaving_exec_menu_mid_cycle_aborts_write` | Salir del menú antes de `WRITE` cancela la escritura |

### 2.4 `register_bank` — `tests/cocotb/register_bank/`
| Prueba | Qué verifica |
|---|---|
| `test_reset_all_zero` | Tras reset, todas las combinaciones de lectura devuelven 0 |
| `test_all_read_port_combinations` | Las 16 combinaciones de `rs1`/`rs2` devuelven el registro correcto en cada puerto |
| `test_x0_write_ignored_and_isolated` | Escribir en x0 no altera x0 ni se filtra a x1-x3 |
| `test_no_write_without_enable` | Sin `write_enable`, un registro conserva su valor |
| `test_reset_clears_written_values` | El reset asíncrono limpia registros ya escritos |

Existe además un testbench equivalente en SystemVerilog (`tests/sv/tb_register_bank.sv`)
usado para la captura de waveforms en Questa.

### 2.5 Sincronización de entradas
| Módulo / Prueba | Qué verifica |
|---|---|
| `sync_double_flop` / `test_reset_forces_zero` | Reset fuerza la salida a 0 |
| `sync_double_flop` / `test_two_cycle_latency_*` | Latencia exacta de 2 flancos en subida y bajada |
| `sync_double_flop` / `test_glitch_between_edges_not_sampled` | Un pulso que no coincide con un flanco no se muestrea |
| `edge_detector` / `test_single_cycle_pulse_on_rising_edge` | Pulso de exactamente un ciclo, sin repetición al mantener la entrada |
| `edge_detector` / `test_no_pulse_on_falling_edge` | Sin pulso al soltar |
| `edge_detector` / `test_one_pulse_per_press` | N pulsaciones generan exactamente N pulsos |
| `reset_bridge` / `test_assert_is_asynchronous` | El reset se aplica de inmediato, sin esperar flanco |
| `reset_bridge` / `test_release_is_synchronous` | La liberación ocurre alineada al reloj, tras 2 flancos |
| `reset_bridge` / `test_short_pulse_still_resets` | Un pulso corto de reset igual provoca un reset completo |

### 2.6 `top_level` (integracion) — `tests/cocotb/top_level/`
| Prueba | Qué verifica |
|---|---|
| `test_reset` | Sistema limpio tras `KEY[0]` |
| `test_immediate_load` | Carga por nibbles escribe en el `rd` configurado |
| `test_x0_protection` | x0 no se escribe por la ruta de carga |
| `test_menu_persistence` | `rd`/`rs1`/`rs2` no cambian al navegar otros menús |
| `test_full_execution_positive` | Protocolo completo `5+3=8`, sin signo |
| `test_full_execution_negative_sign` | `3-5=-2`: signo, magnitud y BCD correctos |
| `test_display_freezes_until_write_in_step_mode` | Los displays solo se actualizan al pasar por `WRITE` |

## 3. Validación en Hardware

Casos ejecutados en la DE10-Standard tras pasar la simulación: ADD positivo,
SUB negativo, AND, SRA con operando negativo, SUB con resultado cero (bandera
Zero), y x0 como fuente. Evidencia en `results.md`.