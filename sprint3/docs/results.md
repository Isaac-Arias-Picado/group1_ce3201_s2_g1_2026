# Resultados — Sprint 3: custom logic y comunicación con host PC

CE 3201 — Taller de Diseño Digital · Tarjeta DE10-Standard · Reloj base 50 MHz

---

## 1. Resumen

| Área | Resultado | Estado |
|------|-----------|--------|
| Simulación Questa | 6 testbenches, 93 tests, 0 fallos | Cumple |
| Simulación cocotb | 51 tests, 51 pasan | Cumple |
| Compilación Quartus | Sin errores. Lazo combinacional eliminado con `x5_pending`. Warnings no bloqueantes (§4) | Cumple |
| Timing (setup y hold) | CLOCK_50: 8.048 ns setup, 0.325 ns hold | Cumple |
| Uso de M10K | 128 bloques M10K, Simple Dual Port (§5) | Cumple, con nota sobre el puerto B |
| Verificación en hardware: procesamiento completo | `read 0x20014` tras una corrida sin timeout = `0x00004000` (16384) | Cumple |
| Verificación en hardware: corte por timeout | x5 = 30 px; píxeles 0 a 29 verificados contra la binarización esperada | Cumple |
| Verificación en hardware (SignalTap) | 2 capturas: el timeout bloquea a la FSM; vJTAG accede con la FSM activa | Cumple |
| Verificación en hardware (lecturas) | 6000 pares escritura-lectura sin lecturas con valor anterior | Cumple (§6). |

---

## 2. Simulación en Questa

Comandos (PowerShell, Windows nativo, en `sprint3\tests\sv`):

```powershell
vsim -c -do run_questa.do -l transcript.log
py parse_logs.py transcript.log
```

Última ejecución: 2026-10-25 02:01, ModelSim - Intel FPGA Edition 2020.1 (compilador 2020.02). Se compilaron 16 archivos de diseño y 6 testbenches con 0 errores; `top_level.sv` se compila con `+define+SIMULATION`.

| # | Testbench | Tests | Fallos | Resultado | Cobertura |
|---|-----------|-------|--------|-----------|-----------|
| 1 | `tb_bus_arbiter` | 22 | 0 | ALL_TESTS_PASSED | vJTAG solo, FSM sola, prioridad de vJTAG (AC 2), backpressure (AC 1), `fsm_block` y `fsm_locked` |
| 2 | `tb_hw_timer` | 11 | 0 | ALL_TESTS_PASSED | Reset, conteo, timeout al llegar al límite, timeout sticky, limpieza con `start` y con `soft_reset` |
| 3 | `tb_custom_logic` | 26 | 0 | ALL_TESTS_PASSED | Salidas de cada estado de la FSM (IDLE, LATCH, READ, WRITE_PIX, WRITE_REQ), 4 píxeles escritos a memoria, x5 = 1 tras el primer píxel completado (un ciclo después de `WRITE_REQ`) y aborto por timeout |
| 4 | `tb_top_level` | 4 | 0 | ALL_TESTS_PASSED | Sistema completo con 4 píxeles: 200 → 255, 50 → 0, 128 → 255, 127 → 0 |
| 5 | `tb_vjtag_bus_bridge` | 22 | 0 | ALL_TESTS_PASSED | Escritura simple, estabilidad de datos bajo stall, cola de un espacio, `overrun` sticky, lecturas y palabra de estado |
| 6 | `tb_top_level_16k` | 8 | 0 | ALL_TESTS_PASSED | Procesamiento de la imagen completa de 16384 píxeles, `done_sticky`, timeout inactivo, FSM en IDLE, entrada sin alterar, contador x5 = 16384, y corte por timeout a mitad de frame con x5 parcial (400 en la corrida de simulación) |

**Total:** 93 tests (22 + 11 + 26 + 4 + 22 + 8), 0 fallos.

Lo que cubre `tb_top_level_16k`: procesamiento de 16384 píxeles de la imagen de prueba, binarización verificada píxel por píxel, bit `done_sticky` activo al terminar, timeout inactivo, FSM en IDLE, entrada sin alterar, contador de píxeles en x5 y un caso de timeout a mitad de frame en el que x5 coincide con los píxeles binarizados.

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
| custom_logic | 8 | PASS | IDLE hasta `start`, umbral en x4, x5 limpio en el arranque, píxel en x3, píxel ≥ umbral → 255, píxel < umbral → 0, contador en x5 (0 y luego 1 tras el primer píxel), aborto por timeout |
| led_hex_driver | 4 | PASS | Reset, escritura de LEDR, escritura de HEX, sin `valid` no hay escritura |

**Total:** 51 tests, 0 fallos. Verilator 5.051, cocotb 2.0.1, Python 3.12.4. `vjtag_bus_bridge` y `top_level` se verifican solo en Questa.

Se agregaron cuatro tests a `test_regfile_32.py`. Verifican que la FSM y el host no corrompan registros cuando escriben al mismo tiempo.

---

## 4. Síntesis y timing en Quartus

Última compilación con el RTL actual (2026-10-25). Sin errores. Ya no aparece el lazo combinacional de 4 nodos (`u_arbiter|fsm_ready`, `u_custom|Selector34~0`) que apareció antes del registro `x5_pending`.

Timing Analyzer (TimeQuest), sin `.sdc` de pines:

| Dominio | Setup slack | Hold slack | TNS (setup) |
|---------|-------------|------------|-------------|
| CLOCK_50 | 8.048 ns | 0.325 ns | 0.000 |
| altera_reserved_tck | 9.666 ns | 0.362 ns | 0.000 |

Ambos dominios cumplen con holgura positiva. Los cruces entre `tck` y `CLOCK_50` pasan sin `set_false_path`, porque el handshake mantiene estable el dato mientras se sincroniza.

Los valores de la compilación anterior (8.984 / 0.338 ns en CLOCK_50) se reemplazan por estos, medidos con el RTL actual.

Warnings que quedan, clasificados:

| Warning | Clasificación |
|---------|---------------|
| `NUM_PARALLEL_PROCESSORS` no especificado | Cosmético. Se puede fijar en el `.qsf` |
| 13 pines de entrada sin uso (`KEY[1..3]`, `SW[0..9]`) | Esperado: el diseño no los usa |
| LogicLock sin licencia | No afecta la síntesis |
| Asignaciones de pines incompletas | Revisar con el reporte de I/O. No afecta la lógica |
| `KEY[0]` como reset asíncrono sobre pin no dedicado (`non-dedicated clock routing`) | Limitación documentada. Lo habitual es sincronizar el reset con dos flip-flops en `CLOCK_50` |
| Conectividad (1 jerarquía) | Revisar el reporte de Connectivity Checks |

## 5. Uso de recursos

Memoria `ram_128kb` (Quartus, RAM Summary, compilación del 2026-10-25):

| Campo | Valor |
|-------|-------|
| Tipo | M10K block |
| Modo | Simple Dual Port, Single Clock |
| Tamaño | 32768 palabras × 32 bits |
| Total block memory bits | 1 048 576 (32768 × 32) |
| Bloques M10K | 128, sin MLABs |
| Port A | Input registers: yes, Output registers: no |
| Port B | Input registers: yes, Output registers: no |

La RAM se sintetizó en M10K y no en lógica. Eso confirma el requisito AC 3.

El atributo `ramstyle = "M10K"` ya se aplica: el warning de inferencia de la compilación anterior desapareció al separar los puertos en bloques síncronos propios.

**Nota sobre el puerto B.** El RTL de `ram_128kb` tiene dos puertos completos. Sin embargo, en `top_level` el puerto B no tiene carga: `b_we = 0`, `b_waddr_raddr = 0`, `b_wdata = 0` y `b_rdata` sin conectar. Quartus lo reduce a Simple Dual Port (un puerto de escritura y uno de lectura, sin escritura del puerto B). El requisito de doble puerto se cumple a nivel de RTL y de cocotb (`ram_128kb.test_port_b_write`), pero **no a nivel de sistema** mientras el puerto B no tenga una carga real. Esta limitación está abierta.

---

## 6. Discusión de resultados

**Validez de la verificación.** Las pruebas en Questa cubren los dos caminos críticos del sistema: el bus con prioridad y backpressure, y el procesamiento completo de la imagen. El testbench de 16384 píxeles usa una imagen de prueba que cruza el umbral, así que una binarización incorrecta en cualquier punto del procesamiento se detectaría.

**Contador de píxeles (x5).** x5 cuenta píxeles completados, no el índice del píxel en curso. Se limpia al llegar `start` y se actualiza un ciclo después de cada confirmación de escritura, desde el registro `x5_pending`. Con esto, un timeout a mitad de frame deja en x5 el número real de píxeles escritos, y el host puede leer ese valor para saber cuántos píxeles son válidos. La versión anterior escribía el índice en cada escritura, lo que dejaba x5 en 16383 al terminar y no distinguía 0 de 1 píxel procesado.

**Lazo combinacional.** La versión que escribía x5 directamente desde `ready` cerraba un lazo `fsm_ready → write_done → reg_we → mmio_ready → bus_ready → fsm_ready`. Quartus lo reportó. Se corrigió con el registro `x5_pending`, y la compilación posterior no lo reporta. Las simulaciones no lo detectaban porque ModelSim evalúa el lazo en pasos discretos.

**Doble escritura.** La versión anterior tenía un estado de espera posterior a `ready`, lo que repetía la escritura del mismo píxel. Se eliminó: cada píxel se escribe una sola vez, con `valid` y `we` en alto hasta `ready`. Como consecuencia, cada píxel tarda un ciclo menos.

**Pérdida de comandos vJTAG.** Durante el desarrollo, el puente descartaba comandos cuando había una transacción pendiente. Eso se corrigió con una cola de un espacio. Con esa cola, dos comandos consecutivos nunca se pierden. Un tercer comando solo se pierde si el bus no responde antes de que llegue. Para evitar esa situación, los comandos interactivos `write` y `read` de `jtag_fpga.py` consultan el estado del puente antes de cada envío y esperan si la cola está llena; `consola.py` no consulta el estado y espacia los accesos con una pausa de 10 ms. Con el host operando de esa forma, no se pierden comandos. Esta garantía depende del software del host; el hardware por sí solo solo protege hasta dos comandos.

**Lecturas stale (hardware).** Se ejecutó una prueba con 2000 pares escritura-lectura de datos aleatorios, para tres retardos entre escritura y lectura (0, 0.01 y 0.1 s): 0 errores en las tres tandas, 6000 operaciones en total. No se observó ninguna lectura con el valor anterior. La prueba cubre escrituras seguidas de lectura; no cubre lecturas consecutivas sin escritura intermedia, que son el patrón de `run_image.py` al leer la salida. Esa variante queda pendiente.

**Procesamiento completo en hardware.** Tras una corrida de imagen sin timeout, `read 0x20014` devolvió `0x00004000` (16384), igual que el check de `tb_top_level_16k`.

**Procesamiento parcial por timeout en hardware.** Con un `TIMER_LIMIT` que cortó a mitad de frame, x5 quedó en 30. Los píxeles 0 a 29 de la RAM de salida coinciden con la binarización de la entrada, lo que confirma que x5 cuenta píxeles escritos también en hardware. Falta documentar la repetibilidad del corte: repetir el mismo `TIMER_LIMIT` y comprobar si x5 cae en un valor parecido. Si varía mucho, el timer no es determinista respecto al procesamiento y hay que anotarlo aquí.

**Último comando del testbench.** En simulación, el puente lanza cada comando en el siguiente flanco de `tck`. Si el testbench no genera flancos después del último comando, ese comando nunca se ejecuta. Esto explicó un fallo inicial de `tb_top_level`. En hardware se espera que no ocurra, porque `jtag_server.tcl` envía BYPASS (`IR = 0`) al final de cada operación; falta confirmarlo con una captura de SignalTap de la transferencia.

**Cruce de dominios.** El handshake con toggles y la sincronización de 3 flip-flops no depende de que el dato llegue en un ciclo específico. Los datos multibit se mantienen estables hasta que llega el reconocimiento. El timing de este cruce se midió con la compilación del 2026-10-25 (§4).

**Ancho de datos.** Ver §8.

**Limitaciones conocidas.**
- El bit `overrun` se limpia solo con reset de la FPGA.
- La cola tiene un espacio. Si el host manda más comandos sin consultar el estado, puede perder comandos.
- La lectura del puente depende de que el host capture DR2 después de que termine la transacción. El TCL no añade una espera explícita.
- La verificación de puertos de pines depende de las restricciones del `.sdc`, que solo cubren entradas y salidas de la tarjeta.
- El puerto B de la RAM no tiene carga en `top_level` (§5).
- El reset `KEY[0]` se usa de forma asíncrona sin sincronizador (§4).

---

## 7. Verificación en hardware (SignalTap)

Capturas de SignalTap sobre las instancias `u_arbiter` (`bus_arbiter`) y `u_ctrl` (`control_regs`), tomadas en la DE10-Standard el 2026/10/21. **Estas capturas son anteriores a los cambios de x5 y de la fase de escritura, y no reflejan el RTL actual.** En el eje horizontal, 0 es la muestra de disparo.

### 7.1 El timeout bloquea a la FSM (AC 8)

Captura 2026/10/21 18:35:51. Antes del disparo, `fsm_valid`, `fsm_ready` y `bus_valid` pulsan juntas: la FSM está transfiriendo píxeles. En la muestra 0 sube `timeout_raw` y, a la vez, `fsm_block`; ambas se mantienen en alto. Desde ese punto la FSM deja de ocupar el bus (`bus_valid` y `fsm_ready` quedan en bajo). `vjtag_valid` y `vjtag_ready` permanecen en bajo durante toda la captura.


![Figura 1. Captura de SignalTap: el timeout levanta fsm_block y la FSM deja de pedir el bus](../img/signaltap_timeout_fsm_block.jpg)

*Figura 1. `timeout_raw` sube en la muestra 0 y `fsm_block` lo sigue; la FSM deja de ocupar el bus.*

### 7.2 vJTAG accede mientras la FSM procesa (AC 2)

Captura 2026/10/21 18:32:47. Durante el procesamiento, `fsm_valid`, `fsm_ready` y `bus_valid` pulsan de forma repetida, con `timeout_raw` y `fsm_block` en bajo. En la muestra 0 aparece un pulso de `vjtag_valid` y `vjtag_ready` sube en el mismo instante: el acceso del host se completa con la FSM activa y sin que haya timeout.


![Figura 2. Captura de SignalTap: acceso de vJTAG mientras la FSM está procesando](../img/signaltap_vjtag_durante_fsm.jpg)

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