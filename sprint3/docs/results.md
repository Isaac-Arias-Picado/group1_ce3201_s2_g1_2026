# Resultados — Sprint 3: custom logic y comunicación con host PC

CE 3201 — Taller de Diseño Digital · Tarjeta DE10-Standard · Reloj base 50 MHz

---

## 1. Resumen

| Área | Resultado | Estado |
|------|-----------|--------|
| Simulación Questa | 6 testbenches, 91 tests, 0 fallos | Cumple |
| Simulación cocotb | 50 tests, 50 pasan | Cumple |
| Compilación Quartus | Sin errores | Cumple |
| Timing (setup y hold) | Slack positivo en ambos dominios | Cumple |
| Uso de M10K | 128 bloques | Cumple |

---

## 2. Simulación en Questa

Comando: `vsim -c -do run_questa.do | Tee-Object -FilePath transcript.log` seguido de `python3 parse_logs.py transcript.log`.

| # | Testbench | Tests | Fallos | Resultado |
|---|-----------|-------|--------|-----------|
| 1 | `tb_bus_arbiter` | 22 | 0 | ALL_TESTS_PASSED |
| 2 | `tb_hw_timer` | 11 | 0 | ALL_TESTS_PASSED |
| 3 | `tb_custom_logic` | 25 | 0 | ALL_TESTS_PASSED |
| 4 | `tb_top_level` | 4 | 0 | ALL_TESTS_PASSED |
| 5 | `tb_vjtag_bus_bridge` | 22 | 0 | ALL_TESTS_PASSED |
| 6 | `tb_top_level_16k` | 7 | 0 | ALL_TESTS_PASSED |

**Total:** 91 tests, 0 fallos. Resumen de `parse_logs.py`:
==================================================
QUESTA TEST SUMMARY
==================================================
Fecha: 2026-10-20 23:26:36
Archivo de log: transcript.log
--------------------------------------------------
Compilacion/simulacion - Errores: 0
Compilacion/simulacion - Warnings: 0
Testbenches ejecutados: 6/6
Tests totales: 91
Tests fallidos: 0
Marcas ALL_TESTS_PASSED: 6/6
--------------------------------------------------
ERRORS=0
WARNINGS=0
ALL_TESTS_PASSED
==================================================


Lo que cubre `tb_top_level_16k`: procesamiento de 16384 píxeles de la imagen de prueba, binarización verificada píxel por píxel, bit `done_sticky` activo al terminar, timeout inactivo, FSM en IDLE, y entrada sin alterar.

---

## 3. Simulación en cocotb

| Módulo | Tests | Resultado |
|--------|-------|-----------|
| bus_arbiter | 6 | PASS |
| ram_128kb | 2 | PASS |
| register_nb | 3 | PASS |
| regfile_32 | 7 | PASS |
| hw_timer | 6 | PASS |
| mmio_router | 7 | PASS |
| control_regs | 8 | PASS |
| custom_logic | 7 | PASS |
| led_hex_driver | 4 | PASS |

**Total:** 50 tests, 0 fallos. Verilator 5.051, cocotb 2.0.1.

Se agregaron cuatro tests a `test_regfile_32.py`. Verifican que la FSM y el host no corrompan registros cuando escriben al mismo tiempo.

---

## 4. Síntesis y timing en Quartus

Compilación sin errores con la plantilla base del repositorio.

Timing Analyzer (TimeQuest), sin `.sdc` de pines:

| Dominio | Setup slack | Hold slack | TNS |
|---------|-------------|------------|-----|
| CLOCK_50 | 8.984 ns | 0.338 ns | 0.000 |
| altera_reserved_tck | 10.388 ns | 0.361 ns | 0.000 |

Ambos dominios cumplen. Los cruces entre `tck` y `CLOCK_50` pasan sin `set_false_path`, porque el handshake mantiene estable el dato mientras se sincroniza.


---

## 5. Uso de recursos

Memoria `ram_128kb` (Quartus, RAM Summary):

| Campo | Valor |
|-------|-------|
| Bloque inferido | M10K (`altsyncram`) |
| Modo | Simple Dual Port, Single Clock |
| Tamaño | 32768 palabras × 32 bits |
| Total block memory bits | 1 048 576 / 5 662 720 (19 %) |
| Bloques M10K totales | 128 |

La RAM se sintetizó en M10K y no en lógica. Eso confirma el requisito AC 3.


## 6. Discusión de resultados

**Validez de la verificación.** Las pruebas en Questa cubren los dos caminos críticos del sistema: el bus con prioridad y backpressure, y el procesamiento completo de la imagen. El testbench de 16384 píxeles usa una imagen de prueba que cruza el umbral, así que una binarización incorrecta en cualquier punto del procesamiento se detectaría.

**Pérdida de comandos vJTAG.** Durante el desarrollo, el puente descartaba comandos cuando había una transacción pendiente. Eso se corrigió con una cola de un espacio. Con esa cola, dos comandos consecutivos nunca se pierden. Un tercer comando solo se pierde si el bus no responde antes de que llegue. Para evitar esa situación, la función `write` de `jtag_fpga.py` consulta el estado del puente antes de cada envío y espera si la cola está llena. Con el host operando de esa forma, no se pierden comandos. Esta garantía depende del software del host; el hardware por sí solo solo protege hasta dos comandos.

**Último comando del testbench.** En simulación, el puente lanza cada comando en el siguiente flanco de `tck`. Si el testbench no genera flancos después del último comando, ese comando nunca se ejecuta. Esto explicó un fallo inicial de `tb_top_level`. En hardware se espera que no ocurra, porque el host envía BYPASS al final de cada operación; esto debe confirmarse con la captura de SignalTap de la transferencia.

**Cruce de dominios.** El handshake con toggles y la sincronización de 3 flip-flops no depende de que el dato llegue en un ciclo específico. Los datos multibit se mantienen estables hasta que llega el reconocimiento. Los resultados de timing confirman que el cruce cumple con holgura positiva.

**Ancho de datos.** Ver 8.

**Limitaciones conocidas.**
- El bit `overrun` se limpia solo con reset de la FPGA.
- La cola tiene un espacio. Si el host manda más comandos sin consultar el estado, puede perder comandos.
- La lectura del puente depende de que el host espere a que termine la transacción antes de capturar DR2.
- La verificación de puertos de pines depende de las restricciones del `.sdc`, que solo cubren entradas y salidas de la tarjeta.

---

## 7. Ancho de datos vJTAG (desviación del PDF)

El PDF indica que `jtag_fpga.py -dw` tiene 8 bits por defecto. El equipo usa 32 bits, por estas razones:

1. Cada píxel se almacena en una palabra de 32 bits, según la sección 1 del PDF.
2. TIMER_LIMIT y THRESHOLD son registros de 32 bits, así que un dato de 8 bits necesitaría cuatro transacciones por registro.
3. El `top_level` está instanciado con DW = 32, y cambiar el default sin cambiar el hardware dejaría el script y la FPGA desalineados.

El parámetro `-dw` sigue aceptando 8, 16, 32 y 64 para pruebas.

---

## 9. Declaración de uso de herramientas de IA

Este proyecto usó Claude (Anthropic) como asistente de desarrollo. Se usó para:

- Redactar y revisar código SystemVerilog, Python y Tcl en los testbenches correspondientes.
- Diagnosticar fallos de simulación a partir de los logs.

Todo el código fue compilado y ejecutado por el equipo en Questa, y el equipo validó cada resultado antes de aceptarlo. Las decisiones de diseño (ancho de datos, cola del puente, convención de registros, desviaciones del PDF) fueron tomadas y justificadas por el equipo, y el equipo es responsable del resultado final y de su sustentación.

---

