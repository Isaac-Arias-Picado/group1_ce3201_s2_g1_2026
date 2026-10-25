# Resultados — Sprint 3: custom logic y comunicación con host PC

CE 3201 — Taller de Diseño Digital · Tarjeta DE10-Standard · Reloj base 50 MHz

---

## 1. Resumen

| Área | Resultado | Estado |
|------|-----------|--------|
| Simulación Questa | 6 testbenches, 90 tests, 0 fallos | Cumple |
| Simulación cocotb | 50 tests, 50 pasan | Cumple |
| Compilación Quartus | Sin errores | Cumple |
| Timing (setup y hold) | Slack positivo en ambos dominios | Cumple |
| Uso de M10K | 128 bloques | Cumple |
| Verificación en hardware (SignalTap) | 2 capturas: el timeout bloquea a la FSM; vJTAG accede con la FSM activa | Evidencia en §7 |

---

## 2. Simulación en Questa

Comandos (PowerShell, Windows nativo, en `sprint3\tests\sv`):

```powershell
vsim -c -do run_questa.do -l transcript.log
py parse_logs.py transcript.log
```

Última ejecución: 2026-10-24 22:32, ModelSim - Intel FPGA Edition 2020.1 (compilador 2020.02). Se compilaron 16 archivos de diseño y 6 testbenches con 0 errores y 0 warnings; `top_level.sv` se compila con `+define+SIMULATION`.

| # | Testbench | Tests | Fallos | Resultado | Cobertura |
|---|-----------|-------|--------|-----------|-----------|
| 1 | `tb_bus_arbiter` | 22 | 0 | ALL_TESTS_PASSED | vJTAG solo, FSM sola, prioridad de vJTAG (AC 2), backpressure (AC 1), `fsm_block` y `fsm_locked` |
| 2 | `tb_hw_timer` | 11 | 0 | ALL_TESTS_PASSED | Reset, conteo, timeout al llegar al límite, timeout sticky, limpieza con `start` y con `soft_reset` |
| 3 | `tb_custom_logic` | 25 | 0 | ALL_TESTS_PASSED | Salidas de cada estado de la FSM (IDLE, LATCH, READ, WRITE_PIX, WRITE_REQ, WRITE_WAIT), 4 píxeles escritos a memoria y aborto por timeout |
| 4 | `tb_top_level` | 4 | 0 | ALL_TESTS_PASSED | Sistema completo con 4 píxeles: 200 → 255, 50 → 0, 128 → 255, 127 → 0 |
| 5 | `tb_vjtag_bus_bridge` | 22 | 0 | ALL_TESTS_PASSED | Escritura simple, estabilidad de datos bajo stall, cola de un espacio, `overrun` sticky, lecturas y palabra de estado |
| 6 | `tb_top_level_16k` | 6 | 0 | ALL_TESTS_PASSED | Procesamiento de la imagen completa de 16384 píxeles, `done_sticky`, timeout inactivo, FSM en IDLE, entrada sin alterar y contador x5 |

**Total:** 90 tests (22 + 11 + 25 + 4 + 22 + 6), 0 fallos. Conteo del transcript: 6 de 6 testbenches terminan con `ALL_TESTS_PASSED`, con `Errors: 0` en cada compilación y en cada simulación.

Tiempos simulados: `tb_top_level` termina en 1 979.75 µs y `tb_top_level_16k` en 1 974.13 µs.

Lo que cubre `tb_top_level_16k`: procesamiento de 16384 píxeles de la imagen de prueba, binarización verificada píxel por píxel, bit `done_sticky` activo al terminar, timeout inactivo, FSM en IDLE, entrada sin alterar y contador de píxeles en x5.

---

## 3. Simulación en cocotb

Comando (dentro del devcontainer, corre los nueve módulos):

```bash
make -C sprint3/tests/cocotb
```

| Módulo | Tests | Resultado | Casos cubiertos |
|--------|-------|-----------|-----------------|
| bus_arbiter | 6 | PASS | vJTAG solo, FSM sola, prioridad de vJTAG (AC 2), backpressure (AC 1), `fsm_block`, `fsm_locked` |
| ram_128kb | 2 | PASS | Escritura y lectura por el puerto A, escritura independiente por el puerto B |
| register_nb | 3 | PASS | Reset, escritura, retención del valor con `we = 0` |
| regfile_32 | 7 | PASS | x0 siempre 0 (AC 4), escritura y lectura de x1–x31, lectura MMIO, escritura de la FSM, la FSM no altera otros registros, escritura MMIO detenida mientras la FSM escribe, lecturas MMIO sin detenerse |
| hw_timer | 6 | PASS | Reset, conteo con `busy`, timeout al llegar a `timer_limit`, timeout sticky, limpieza con `start` y con `soft_reset` |
| mmio_router | 7 | PASS | Rangos de RAM, regfile, LEDR/HEX y CTRL, RAZ y WI en direcciones no mapeadas (AC 7), límites exactos de cada rango |
| control_regs | 8 | PASS | TIMER_LIMIT y THRESHOLD (lectura/escritura), pulsos `start` y `soft_reset`, `busy`, `done` sticky, `timeout` sticky, `start` limpia los bits sticky |
| custom_logic | 7 | PASS | IDLE hasta `start`, umbral en x4, píxel en x3, píxel ≥ umbral → 255, píxel < umbral → 0, contador en x5, aborto por timeout |
| led_hex_driver | 4 | PASS | Reset, escritura de LEDR, escritura de HEX, sin `valid` no hay escritura |

**Total:** 50 tests, 0 fallos. Verilator 5.051, cocotb 2.0.1, Python 3.12.4. `vjtag_bus_bridge` y `top_level` se verifican solo en Questa.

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

**Pérdida de comandos vJTAG.** Durante el desarrollo, el puente descartaba comandos cuando había una transacción pendiente. Eso se corrigió con una cola de un espacio. Con esa cola, dos comandos consecutivos nunca se pierden. Un tercer comando solo se pierde si el bus no responde antes de que llegue. Para evitar esa situación, los comandos interactivos `write` y `read` de `jtag_fpga.py` consultan el estado del puente antes de cada envío y esperan si la cola está llena; `consola.py` no consulta el estado y espacia los accesos con una pausa de 10 ms. Con el host operando de esa forma, no se pierden comandos. Esta garantía depende del software del host; el hardware por sí solo solo protege hasta dos comandos.

**Último comando del testbench.** En simulación, el puente lanza cada comando en el siguiente flanco de `tck`. Si el testbench no genera flancos después del último comando, ese comando nunca se ejecuta. Esto explicó un fallo inicial de `tb_top_level`. En hardware se espera que no ocurra, porque `jtag_server.tcl` envía BYPASS (`IR = 0`) al final de cada operación; falta confirmarlo con una captura de SignalTap de la transferencia.

**Cruce de dominios.** El handshake con toggles y la sincronización de 3 flip-flops no depende de que el dato llegue en un ciclo específico. Los datos multibit se mantienen estables hasta que llega el reconocimiento. Los resultados de timing confirman que el cruce cumple con holgura positiva.

**Ancho de datos.** Ver 8.

**Limitaciones conocidas.**
- El bit `overrun` se limpia solo con reset de la FPGA.
- La cola tiene un espacio. Si el host manda más comandos sin consultar el estado, puede perder comandos.
- La lectura del puente depende de que el host espere a que termine la transacción antes de capturar DR2.
- La verificación de puertos de pines depende de las restricciones del `.sdc`, que solo cubren entradas y salidas de la tarjeta.

---

## 7. Verificación en hardware (SignalTap)

Capturas de SignalTap sobre las instancias `u_arbiter` (`bus_arbiter`) y `u_ctrl` (`control_regs`), tomadas en la DE10-Standard el 2026/10/21. En el eje horizontal, 0 es la muestra de disparo.

### 7.1 El timeout bloquea a la FSM (AC 8)

Captura 2026/10/21 18:35:51. Antes del disparo, `fsm_valid`, `fsm_ready` y `bus_valid` pulsan juntas: la FSM está transfiriendo píxeles. En la muestra 0 sube `timeout_raw` y, a la vez, `fsm_block`; ambas se mantienen en alto. Desde ese punto la FSM deja de ocupar el bus (`bus_valid` y `fsm_ready` quedan en bajo). `vjtag_valid` y `vjtag_ready` permanecen en bajo durante toda la captura.

<!-- AGREGAR IMAGEN: captura de SignalTap del 2026/10/21 18:35:51 (timeout_raw y fsm_block suben en la muestra 0) -->

![Figura 1. Captura de SignalTap: el timeout levanta fsm_block y la FSM deja de pedir el bus](img/signaltap_timeout_fsm_block.jpg)

*Figura 1. `timeout_raw` sube en la muestra 0 y `fsm_block` lo sigue; la FSM deja de ocupar el bus.*

### 7.2 vJTAG accede mientras la FSM procesa (AC 2)

Captura 2026/10/21 18:32:47. Durante el procesamiento, `fsm_valid`, `fsm_ready` y `bus_valid` pulsan de forma repetida, con `timeout_raw` y `fsm_block` en bajo. En la muestra 0 aparece un pulso de `vjtag_valid` y `vjtag_ready` sube en el mismo instante: el acceso del host se completa con la FSM activa y sin que haya timeout.

<!-- AGREGAR IMAGEN: captura de SignalTap del 2026/10/21 18:32:47 (pulso de vjtag_valid / vjtag_ready en la muestra 0) -->

![Figura 2. Captura de SignalTap: acceso de vJTAG mientras la FSM está procesando](img/signaltap_vjtag_durante_fsm.jpg)

*Figura 2. Un acceso de vJTAG (`vjtag_valid` y `vjtag_ready` en la muestra 0) ocurre mientras la FSM está activa.*

---

## 8. Ancho de datos vJTAG (desviación del PDF)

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

