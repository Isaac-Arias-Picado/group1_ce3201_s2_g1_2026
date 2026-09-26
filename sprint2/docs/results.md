# Resultados — Sprint 2

## 1. Resumen de Verificación

| Nivel | Herramienta | Alcance | Resultado |
|---|---|---|---|
| Unitario | cocotb + Verilator | `input_fsm` (6), `exec_fsm` (6), `register_bank` (5), `sync_double_flop` (4), `edge_detector` (4), `reset_bridge` (3) | 28/28 PASS |
| Integración | cocotb + Verilator | `top_level` (7) | 7/7 PASS |
| Integración | Questa | `tb_register_bank` (9), `tb_top_level` (14) | 23/23 PASS, 0 errores, 0 warnings |
| Hardware | DE10-Standard | 6 casos (sección 4) | 6/6 correctos |
| Síntesis | Quartus Prime | Restricción de 50 MHz | Fmax 105.57 MHz, slack +10.528 ns |

La suite de cocotb corre automáticamente en el Gatekeeper de CI. La simulación
en Questa se ejecuta localmente y el CI valida su resultado
a través de `tests/sv/questa_test_summary.log`.

## 2. Evidencia de Simulación en Questa

### 2.1 Do-files

| Archivo | Función |
|---|---|
| `tests/sv/run_questa.do` | Compila todo el diseño, ejecuta ambos testbenches en modo batch y graba `questa_waves.wlf` y `top_level.wlf` con todas las señales (`log -r /*`) |
| `tests/sv/wave_top_level.do` | Selección y formato de señales para visualizar `top_level.wlf`: agrupación por bloque funcional, radix con signo para datos, nombres de estado para las FSMs |
| `tests/sv/parse_logs.py` | Procesa el transcript, suma los resultados de todas las compilaciones y testbenches, y genera `questa_test_summary.log` |

Reproducción (desde `sprint2/tests/sv/`):

    vsim -c -do run_questa.do -l transcript.log
    python parse_logs.py transcript.log
    vsim -view top_level.wlf -do wave_top_level.do

La simulación usa `-voptargs=+acc` para conservar la visibilidad de señales
internas tras la optimización de Questa. El aviso `vopt-10908`, consecuencia
directa de ese flag, se suprime explícitamente por su ID.

### 2.2 Escenario 1 — ADD en modo paso a paso

`alu_result` vale 8 desde antes de `COMPUTE` (la ALU es combinacional), pero
`display_value` permanece en 0 hasta el flanco posterior a `WRITE`. Cada estado
avanza exactamente con un pulso de `KEY[1]`.

![Escenario 1](./img/wave_esc1_add.png)

### 2.3 Escenario 2 — SUB con resultado negativo

`display_value` retiene el 8 del escenario anterior durante `COMPUTE`. En
`WRITE` se actualizan juntos `x3_out` (-2), `display_value` (-2), `sign_bit`
(0->1) y `magnitude` (8->2). Al salir del menú de ejecución, la FSM vuelve a `IDLE`.

![Escenario 2](./img/wave_esc2_sub.png)

### 2.4 Escenario 3 — Protección de x0

Tras intentar cargar `0x1234` en `x0`, `x1` y `x2` conservan sus valores (3 y 5):
la escritura no se filtra a otro registro. `x0 + x0` produce 0.

![Escenario 3](./img/wave_esc3_x0.png)

## 3. Síntesis y Timing (Quartus Prime)

Restricción aplicada en `quartus/sprint2_constraints.sdc`:

    create_clock -name CLOCK_50 -period 20.000 [get_ports {CLOCK_50}]

| Métrica | Valor | Fuente |
|---|---|---|
| Fmax (`CLOCK_50`) | 105.57 MHz | `top_level.sta.rpt` |
| Setup slack (modelo lento) | +10.528 ns | `top_level.sta.rpt` |
| Pines de E/S | 67 | `top_level.fit.rpt` |
| Lógica (ALMs) | N/A | `top_level.map.rpt` |
| Registros | 112 | `top_level.map.rpt` |

El diseño cumple la restricción de 50 MHz con un margen de casi la mitad del
período. Los reportes completos están en `sprint2/output_files/`.

## 4. Validación en Hardware

Todos los casos se ejecutaron en modo paso a paso; las fotos corresponden al
estado `WRITE`. Banderas en `LEDR[7:4]` en orden N, Z, C, V.

| # | Operación | Esperado | Banderas | Evidencia |
|---|---|---|---|---|
| H1 | ADD 5 + 3 | 00008 | 0 0 0 0 | ![H1](./img/hw_h1_add.jpg) |
| H2 | ADD x0 + 7 | 00007 | 0 0 0 0 | ![H2](./img/hw_h2_x0.jpg) |
| H3 | SUB 3 − 5 | −00002 | 1 0 0 0 | ![H3](./img/hw_h3_neg.jpg) |
| H4 | AND 0x00FF & 0x0F0F | 00015 | 0 0 0 0 | ![H4](./img/hw_h4_and.jpg) |
| H5 | SRA −8 >> 1 | −00004 | 1 0 0 0 | ![H5](./img/hw_h5_sra.jpg) |
| H6 | SUB 5 − 5 | 00000 | 0 1 1 0 | ![H6](./img/hw_h6_sub0.jpg) |

En H6, `Carry=1` sigue la convención ARM (sin préstamo); ver `ICD.md`.

## 5. Hallazgos y Correcciones

| # | Hallazgo | Detectado por | Corrección |
|---|---|---|---|
| 1 | `magnitude` usaba `~` (complemento a uno): los negativos se mostraban con magnitud menor en 1 | cocotb (`test_full_execution_negative_sign`) | Negación aritmética `-display_value` ||
| 2 | Los displays mostraban el cálculo en vivo de la ALU, sin esperar la confirmación de `exec_fsm` | Hardware (modo paso a paso) | Registro `display_value`, actualizado solo con `exec_write_enable` |
| 3 | Al mover los switches de menú, transiciones mecánicas momentáneas hacían avanzar `exec_fsm` de forma no deseada | Hardware | Registro `menu_sync` que sincroniza `SW[7:6]` antes de todas las FSMs y la lógica de captura |
| 4 | `rd`/`rs1`/`rs2`/`opcode` eran combinacionales y se perdían al cambiar de menú | Revisión de código | Captura registrada en el flanco de `KEY[2]` |
| 5 | Los `unique case` de lectura de `register_bank` no tenían `default`: warning `vsim-8315` con `X` en t=0 | Questa (simulador de 4 estados) | `default` en ambos multiplexores |
| 6 | `parse_logs.py` solo leía el primer resultado del transcript (`re.search`) | Revisión al integrar el segundo testbench | Suma de todas las coincidencias y verificación de 2/2 testbenches |
| 7 | Makefiles de cocotb con `$(PWD)` fallaban al invocarse con `make -C` | Ejecución desde el Makefile raíz | `$(CURDIR)` |
| 8 | Asignaciones residuales `KEY`/`KEY0` en el `.qsf` (convención del Sprint 1) | Quartus (`Ignored Assignments`) | Eliminadas del `.qsf` |

## 6. Limitaciones Conocidas

- **Banderas en vivo:** `LEDR[7:4]` refleja `alu_flags` directamente, mientras
  que los displays muestran el último resultado confirmado. Durante `COMPUTE`,
  las banderas pueden corresponder a la operación nueva mientras el display
  muestra la anterior. En `WRITE` y `DONE` ambos coinciden.
- **`SW[9:8]`:** reservados, sin función en este sprint.