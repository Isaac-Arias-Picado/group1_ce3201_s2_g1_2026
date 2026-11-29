# Evidencia de Atributos: Diseño (DI) y Herramientas de Ingeniería (HI)

**Proyecto:** Microcontrolador RV32I para cálculo de histograma y binarización de imágenes con interfaz vJTAG
**Curso:** CE-3201 Taller de Diseño Digital
**Equipo:** Isaac Arias, Josue Perez
**Criterio de aceptación:** AC 13

---

## 1. Introducción

Este documento reúne la evidencia de dos atributos del programa:

- **Diseño (DI):** contraste técnico entre el procesador RV32I del proyecto final y el acelerador dedicado (FSM de `custom_logic.sv`) del Sprint 3, con métricas tomadas de los reportes de Quartus (`.map.rpt`, `.fit.rpt` y `.sta.rpt`).
- **Herramientas de Ingeniería (HI):** justificación de las herramientas de prueba, simulación y validación usadas, con su alcance y sus limitaciones.

**Fuentes de los datos:**

| Diseño | Reportes | Versión de Quartus | Dispositivo |
|---|---|---|---|
| Sprint 3 (FSM) | `sprint3/output_files/vjtag_demo_top.{map,fit,sta}.rpt` | 20.1.1 Lite | `5CSXFC6D6F31C6` |
| Proyecto final (RV32I) | `sprint4/output_files/top_level.{map,fit,sta}.rpt` | 25.1std Lite | `5CSXFC6D6F31C6` |

Las cifras del proyecto final y el camino crítico (sección 2.4) corresponden a la compilación sin la instancia de SignalTap (ver `results.md` §9); la sección 2.7 compara ambas compilaciones.

---

## 2. Atributo DI: RV32I frente al acelerador dedicado del Sprint 3

### 2.1 Diseños comparados

| Característica | Sprint 3: FSM dedicada | Proyecto final: RV32I |
|---|---|---|
| Procesamiento | Máquina de estados fija (`custom_logic.sv`) | CPU RV32I multiciclo + firmware (`firmware.s`) |
| Tarea | Binarización | Histograma + binarización |
| Programabilidad | Ninguna: cambiar el algoritmo exige rediseñar el RTL | Total: cambiar el algoritmo exige cambiar el firmware |
| Uso de la ALU | Una resta por píxel, operación fija | ALU completa de 10 operaciones, seleccionada por instrucción |
| Banco de registros | Subordinado MMIO, la FSM usa 5 registros | Interno al CPU, 31 registros de propósito general |
| Memoria | Una RAM de 128 KB | Cuatro RAM: instrucciones (8 KB), entrada (64 KB), salida (64 KB), histograma (1 KB) |
| Buses hacia la memoria | Un manager de procesamiento (FSM) | Dos managers de procesamiento (fetch y datos, Harvard) |

Ambos sistemas comparten la infraestructura de comunicación: `vjtag_interface`, `vjtag_bus_bridge`, árbitro, router MMIO y periféricos LEDR/HEX.

### 2.2 Área

| Recurso | Reporte | Sprint 3 | Proyecto final | Diferencia |
|---|---|---|---|---|
| ALMs | `.fit.rpt` | 1 022 (2 %) | 1 835 (4 %) | +813 (+80 %) |
| ALUTs combinacionales | `.map.rpt` | 1 210 | 2 210 | +1 000 (+83 %) |
| Registros | `.fit.rpt` | 1 801 | 2 096 | +295 (+16 %) |
| Registros | `.map.rpt` | 1 752 | 1 788 | +36 (+2 %) |
| Bloques DSP | `.fit.rpt` | 0 | 1 | +1 |
| Pines | `.fit.rpt` | 67 | 67 | — |

**Lógica combinacional (+80 % en ALMs, +83 % en ALUTs).** El crecimiento viene del procesador. La FSM del Sprint 3 ejecutaba una sola operación fija por píxel; el RV32I necesita:

- el decodificador de la unidad de control para 28 instrucciones,
- los generadores de inmediatos de cinco formatos (I, S, B, U, J),
- los multiplexores de operandos de la ALU y de escritura al banco de registros,
- la ALU completa, incluido un desplazador de 32 bits (SLL, SRL, SRA),
- la lógica de decisión de saltos y el cálculo del siguiente PC.

Varios módulos del proyecto final no son parte del procesamiento y también suman lógica: `hex_display` y `hex_view` (conversión a decimal del índice y vista del estado y el PC con `SW[1]`), `step_clock` (modo paso a paso, AC 4) y las dos instancias de `cpu_step_adapter`, que permiten detener solo el CPU mientras el bus sigue a 50 MHz. El reporte de ajuste por entidad les atribuye 94,0 ALMs a `hex_display`, 9,0 a `hex_view`, 2,0 a `step_clock` y 15,1 a los dos `cpu_step_adapter`.

**Bloque DSP.** El único DSP lo infiere Quartus en `hex_view`, que arma el número `estado × 10 000 + PC` para mostrar el estado de la FSM y el PC en los displays durante el paso a paso (`SW[1] = 1`). El CPU no usa DSP: la ALU no multiplica (RV32I base no incluye la extensión M).

**Registros (+16 % en el ajuste, +2 % en la síntesis).** La cantidad casi no cambia porque el banco de 32 registros (992 bits) ya existía en el Sprint 3 como subordinado del bus; en el proyecto final pasó al interior del CPU. Lo nuevo es el PC, el IR, el registro del dato leído (96 bits) y los dos `cpu_step_adapter` (respuesta guardada de 32 bits más un bit de estado cada uno, 66 bits). La diferencia entre síntesis y ajuste se debe a registros duplicados por el Fitter para reducir el fanout.

### 2.3 Memoria

| Recurso | Sprint 3 | Proyecto final | Diferencia |
|---|---|---|---|
| Bits de memoria de bloque | 1 048 576 (19 %) | 1 122 304 (20 %) | +73 728 |
| Bloques M10K | 128 (23 %) | 136 (25 %) | +8 |
| Bits de MLAB | 0 | 0 | — |

| Memoria del proyecto final | Profundidad × ancho | Bits |
|---|---|---|
| Instrucciones (IMEM) | 2 048 × 32 | 65 536 |
| Imagen de entrada | 16 384 × 32 | 524 288 |
| Imagen de salida | 16 384 × 32 | 524 288 |
| Histograma | 256 × 32 | 8 192 |
| **Total** | | **1 122 304** |

El total coincide exactamente con el reporte: las cuatro memorias se infirieron como M10K y no se usaron MLAB.

Los búferes de imagen ocupan casi toda la memoria en los dos diseños (1 048 576 bits). La diferencia de 73 728 bits tiene dos componentes:

- **65 536 bits (7 M10K): el costo de la programabilidad.** Es la memoria de instrucciones, que la FSM no necesitaba porque su algoritmo estaba fijo en hardware.
- **8 192 bits (1 M10K): funcionalidad nueva.** Es el arreglo del histograma, que el Sprint 3 no calculaba.

### 2.4 Frecuencia máxima y camino crítico

| Métrica (`CLOCK_50`) | Sprint 3 | Proyecto final |
|---|---|---|
| Fmax, modelo lento 85 °C | 83,67 MHz | 60,41 MHz |
| Fmax, modelo lento 0 °C | 85,18 MHz | 62,11 MHz |
| Holgura de setup, lento 85 °C | +8,048 ns | +3,447 ns |
| Holgura de hold, lento 85 °C | +0,325 ns | +0,383 ns |
| Margen sobre 50 MHz | 67 % | 21 % |

Los dos diseños cumplen la restricción de 50 MHz sin holguras negativas, pero el RV32I pierde un 28 % de Fmax.

**Camino crítico del proyecto final.** Se extrajo de la compilación de los reportes, con la restricción de `top_level.sdc` cargada (modelo lento a 85 °C, holgura de +3,447 ns):

```tcl
report_timing -setup -npaths 1 -detail full_path -to_clock CLOCK_50 -file camino_critico.txt
```

El reporte completo está en [`assets/timing/camino_critico.txt`](assets/timing/camino_critico.txt).

| Propiedad | Valor |
|---|---|
| Origen | `rv32i_cpu\|datapath\|ir_reg[23]` (copia duplicada por el Fitter) |
| Destino | `ram_m10k:u_img_in\|...\|ram_block1a7~porta_we_reg` (habilitación de escritura de la M10K) |
| Retardo de datos | 16,691 ns |
| Niveles lógicos | 12 |
| Interconexión / celdas | 10,870 ns (65 %) / 5,821 ns (35 %) |
| Skew de reloj | +0,308 ns |

| # | Tramo | Nodos del reporte | Tiempo acumulado | Retardo del tramo |
|---|---|---|---|---|
| 0 | Salida del registro de origen | `ir_reg[23]~DUPLICATE` (fanout 51) | 3,780 ns | — |
| 1 | Banco de registros: puerto de lectura | `u_regfile\|Mux36~2`, `Mux36~4` | 7,664 ns | 3,884 ns |
| 2 | Datapath: selección de operando | `Mux27~0` (fanout 38) | 8,315 ns | 0,651 ns |
| 3 | ALU: suma y selección del resultado | `u_alu\|Selector17~2`, `Selector28~6`, `Selector28~9` | 12,369 ns | 4,054 ns |
| 4 | Árbitro: multiplexor de dirección del bus | `u_arb\|Selector28~4` (fanout 280) | 13,412 ns | 1,043 ns |
| 5 | Router: decodificación y `valid` del subordinado | `u_router\|Equal5~*`, `Selector0~5` (fanout 48) | 16,014 ns | 2,602 ns |
| 6 | M10K: decodificador interno de bloques | `u_img_in\|...\|decode2\|eq_node[0]~1` (fanout 32) | 17,140 ns | 1,126 ns |
| 7 | Habilitación de escritura de la M10K | `ram_block1a7\|portawe` | 20,471 ns | 3,331 ns |

**Interpretación.**

1. **Qué recorre el camino.** `ir_reg[23]` pertenece al campo `rs2` de la instrucción (bits 24:20) y selecciona el registro que entrega el segundo puerto de lectura del banco. Ese valor pasa por el multiplexor del operando B, entra a la ALU y su resultado sale sin registrar como dirección de datos (`dmem_addr = alu_result`). El árbitro coloca la dirección en el bus, el router la decodifica y activa el `valid` del subordinado, y dentro de la memoria un decodificador elige cuál de los 64 bloques M10K que forman la imagen recibe la escritura. Todo ocurre en un solo ciclo.

2. **Es un camino estructural, pero su versión funcional es casi igual de larga.** Ninguna instrucción recorre el camino completo: en un acceso a memoria el operando B de la ALU es el inmediato, no `rs2`, y `rs2` solo pasa por la ALU en las instrucciones tipo R y en los saltos, que no acceden a memoria. Además, el destino reportado (`u_img_in`) es una región que el CPU no puede escribir por los permisos del router. El análisis estático no conoce la FSM ni los permisos y cuenta el camino de todos modos. Sin embargo, un `sw` real (dirección `rs1 + inmediato` hacia la imagen de salida o el histograma) recorre los mismos tramos 3 a 7, que suman unos 12 ns de los 16,7 ns del camino. La frecuencia funcional del diseño, por lo tanto, no sería mucho mayor que la reportada.

3. **La causa de fondo es que la dirección de datos no está registrada.** La salida de la ALU va directo al bus, de modo que el cálculo de la dirección, el arbitraje, la decodificación del router y la selección del bloque de memoria quedan encadenados en un mismo ciclo. A esto se suma un costo propio de las memorias grandes: una imagen de 16 384 palabras se reparte en 64 bloques M10K, y Quartus agrega un decodificador para elegir el bloque (tramos 6 y 7, 4,457 ns), que las memorias más pequeñas no necesitan.

4. **El enrutamiento domina el retardo.** El 65 % del retardo es interconexión, y el camino pasa por nodos de fanout alto: 280 en el multiplexor del árbitro, 51 en el bit del IR (que el Fitter duplicó para repartir la carga) y 48 en el router. Optimizar la lógica por sí sola mejoraría poco; la ganancia está en cortar el camino con registros.

### 2.5 Desempeño

El área y la frecuencia no muestran todo el costo de la programabilidad: también hay que comparar cuántos ciclos toma la misma tarea. Ambos diseños operan a 50 MHz.

| Métrica | FSM del Sprint 3 | RV32I |
|---|---|---|
| Ciclos por píxel, binarización | 6 | 40–45 (etapa C) |
| Ciclos por píxel, histograma | — | 53 (etapa B) |
| Binarización de 16 384 píxeles | 98 304 ciclos (1,97 ms) | 655 360–737 280 ciclos (13,1–14,7 ms) |
| Tarea completa | 98 304 ciclos (1,97 ms) | 1 528 643–1 610 563 ciclos (30,6–32,2 ms) |

- **FSM:** los 6 ciclos por píxel salen de los estados de `custom_logic.sv` (lectura de 2 ciclos, escritura al registro, ALU y escritura de 2 ciclos) y coinciden con los 1,97 ms medidos en la simulación de 16 384 píxeles del Sprint 3.
- **RV32I:** las cifras salen del modelo de ciclos de `results.md` §3.3, validado contra la simulación en §5.4 (coincidencia exacta para N = 16, 32 y 64; CPI promedio de 4,97). El rango depende de cuántos píxeles superan el umbral. En la placa, `run_system.py` detectó `done` a los 0,11 s; ese valor está limitado por el periodo de sondeo del host (0,1 s) y no mide el tiempo de cómputo.

Para la misma tarea (binarizar), el RV32I es **unas 7 veces más lento** que la FSM. La causa es el modelo de ejecución: la FSM hace en un estado lo que el procesador hace con una instrucción completa (fetch de 2 ciclos, decodificación y ejecución), y además el procesador ejecuta instrucciones de control del lazo (incremento del índice y salto) que la FSM resolvía con su propio contador.

### 2.6 Discusión: el costo de la programabilidad

| Eje | Resultado del RV32I frente a la FSM |
|---|---|
| Lógica | ≈1,8 veces más ALMs |
| Memoria | +7 M10K para instrucciones y +1 para el histograma (+6 % de bloques) |
| Frecuencia | −28 % de Fmax (ambos cumplen 50 MHz) |
| Desempeño | ≈7 veces más ciclos para la binarización |
| Flexibilidad | El histograma se agregó escribiendo firmware, sin cambiar el hardware |

El procesador paga en los tres ejes físicos a cambio de flexibilidad. Agregar el histograma a la FSM habría exigido rediseñar la máquina de estados, volver a verificarla y volver a sintetizar; en el RV32I fue escribir la etapa B de `firmware.s`, y el mismo hardware puede ejecutar cualquier otro algoritmo que quepa en 2 048 instrucciones.

La elección depende del contexto:

- **Acelerador dedicado:** conviene cuando el algoritmo es fijo y el desempeño o el área son críticos.
- **Procesador:** conviene cuando el algoritmo puede cambiar, cuando hay varias tareas o cuando el tiempo de desarrollo pesa más que los ciclos por dato.

**Mejoras posibles del RV32I.** El análisis del camino crítico sugiere dos opciones. No se implementaron ni se cuantificaron: al cortar un camino, otro pasa a ser el crítico, de modo que la nueva Fmax solo se conoce volviendo a sintetizar.

| Mejora | Qué corta | Costo |
|---|---|---|
| Registrar la salida de la ALU (registro *ALUOut* del multiciclo de Harris & Harris) | Separa el cálculo de la dirección (tramos 1 a 3) del bus y la memoria (tramos 4 a 7) | 32 registros; los accesos `lw`/`sw` toman un ciclo más |
| Registrar la dirección y el `valid` a la salida del router | Separa el arbitraje y la decodificación (tramos 4 y 5) de la memoria (tramos 6 y 7) | Un ciclo más de latencia en todos los accesos al bus, incluido el fetch |

### 2.7 Costo de la instrumentación con SignalTap

La compilación con la instancia de SignalTap usada en la validación física (AC 12) permite medir el costo del instrumento de depuración. La instancia muestrea 80 señales a `CLOCK_50` con un búfer de 2 048 muestras.

| Recurso | Sin SignalTap | Con SignalTap | Costo de SignalTap |
|---|---|---|---|
| ALMs | 1 835 | 2 445 | +610 (+33 %) |
| Registros | 2 096 | 3 747 | +1 651 (+79 %) |
| Bits de memoria de bloque | 1 122 304 | 1 288 192 | +165 888 |
| Bloques M10K | 136 | 153 | +17 |
| Fmax `CLOCK_50` (lento 85 °C) | 60,41 MHz | 58,56 MHz | −1,85 MHz |
| Holgura de setup `CLOCK_50` (lento 85 °C) | +3,447 ns | +2,924 ns | −0,523 ns |

Los 165 888 bits del búfer equivalen a 81 bits × 2 048 muestras (las 80 señales y la marca de discontinuidad del calificador de almacenamiento) y ocupan 17 bloques M10K. La instrumentación agrega un tercio de la lógica y casi el doble de los registros del diseño, y reduce la Fmax un 3 %, lo que justifica tomar las métricas del sistema sin ella. La reducción de holgura se debe a que la instancia cambia la ubicación de la lógica en el dispositivo.

### 2.8 Limitaciones de la comparación

- **Versiones distintas de Quartus** (20.1 en el Sprint 3, 25.1 en el proyecto final). Los algoritmos de síntesis y ajuste cambian entre versiones, por lo que las diferencias pequeñas no son concluyentes.
- **Los diseños no hacen la misma tarea.** El Sprint 3 no calcula el histograma; la comparación de desempeño se normalizó a la binarización.
- **Módulos ajenos al procesamiento.** `hex_display`, `hex_view`, `step_clock` y `cpu_step_adapter` existen solo en el proyecto final y aumentan su área.
- **Desglose por módulo.** El reporte por entidad atribuye 1 244,1 de los ALMs del proyecto final a `rv32i_cpu`, incluido su banco de registros, que en el Sprint 3 estaba fuera del procesamiento; por eso la diferencia total no equivale al costo exclusivo del CPU.

---

## 3. Atributo HI: justificación de las herramientas

### 3.1 Herramientas y criterio de elección

| Herramienta | Uso en el proyecto | Por qué se eligió | Limitación |
|---|---|---|---|
| **cocotb + Verilator** | Pruebas unitarias por módulo, testbench del docente (28 instrucciones), pruebas E2E y CI | Verilator compila el RTL a C++ y es el simulador abierto más rápido; corre en el devcontainer y en GitHub Actions. cocotb permite escribir los modelos de referencia en Python (NumPy) | Simulador de dos estados: no modela `X` ni `Z`, por lo que no detecta lógica sin inicializar |
| **Questa** | Simulación del sistema con colisiones host/CPU, formas de onda `.wlf` y scripts `.do` | Simulador de cuatro estados exigido por el curso; propaga `X` y revela registros sin inicializar y lecturas fuera de tiempo | Requiere licencia y Windows; no forma parte del CI |
| **Verible + `check_line_style.py`** | Lint de estilo y de `case` sin `default` en cada PR | Detecta inferencia de latches y violaciones de estilo antes de sintetizar | Solo verifica reglas de estilo, no funcionalidad |
| **GitHub Actions + devcontainer (Docker)** | Gatekeeper de cada PR: lint, pruebas cocotb, testbench del docente y validación de artefactos | El CI ejecuta el contenedor del repositorio (Verilator 5.051), el mismo del devcontainer; las corridas fuera de él usaron Verilator 5.036; ningún cambio entra a `dev` sin pasar las pruebas | Solo herramientas abiertas; Quartus y Questa quedan fuera |
| **Toolchain GNU RISC-V** | Ensamblado de `firmware.s` y `firmware_sin_hist.s` a sus `.hex` | Ensamblador estándar: traduce las pseudoinstrucciones (`li`, `j`, `ble`…) a las 28 instrucciones nativas | Requiere convertir el formato de `objcopy` al de `$readmemh` |
| **Quartus Prime (síntesis y Timing Analyzer)** | Área, Fmax, holguras y camino crítico | Herramienta obligatoria para la DE10-Standard; su análisis estático es la única forma de garantizar la temporización | Análisis estructural: incluye caminos que la FSM nunca activa (sección 2.4) |
| **SignalTap** | Validación en hardware a 50 MHz (AC 12) | Observa el comportamiento real del circuito en la FPGA, que ningún simulador garantiza | Búfer limitado (2K muestras); consume recursos (sección 2.7); agregar señales exige recompilar |
| **Python host + servidor TCL simulado** | Carga del firmware y de la imagen, validación contra NumPy; pruebas del host sin la placa | Separa los errores del host de los del hardware y permite probar casos límite (timeout, CPU sin respuesta) sin la tarjeta | El servidor simulado modela el algoritmo, no ejecuta el firmware |

### 3.2 Complementariedad: qué encontró cada herramienta

Ninguna herramienta cubre todo. La evidencia de que el flujo funciona es que cada nivel detectó defectos que el anterior no podía ver:

| Defecto u observación | Herramienta que lo detectó | Por qué las otras no lo detectaban |
|---|---|---|
| El datapath tomaba `dmem_rdata` directamente en MEM_WB y cargaba un valor incorrecto en los `lw` (`results.md` §6) | Prueba E2E con cocotb y memorias reales | El testbench del docente mantiene el dato después del `ready`; las memorias reales no |
| Formato de `firmware.hex` incompatible con `$readmemh` en Verilator | Prueba E2E con cocotb | El testbench del docente entrega las instrucciones desde Python, sin archivo |
| El router no decodificaba IMG_SIZE (`0x50010`) y el firmware no detectaba `done` | Prueba E2E con cocotb | Las pruebas unitarias del router usaban el mapa original |
| Colisiones entre el host y el CPU en el bus | Questa (`results.md` §5.2) | Requiere el sistema completo con el puente vJTAG y formas de onda de cuatro estados |
| Fetch abortado de un ciclo tras `done` (petición en `0x94` que llega al árbitro sin recibir `ready`), por la latencia de un ciclo del registro `cpu_run`; persiste tras el rediseño del paso a paso | SignalTap (`results.md` §9.4) | Ninguna prueba de simulación verificaba los ciclos posteriores a `done` |
| Camino crítico estructural a través del árbitro y el router | Timing Analyzer (sección 2.4) | Es una propiedad física del circuito, invisible en simulación funcional |
| En el paso a paso original, el reloj compuerteado detenía también el bus y el puente vJTAG: el START necesitaba pulsaciones para llegar y las lecturas del host devolvían el valor anterior | Ejecución en placa con SignalTap y el estado del puente (`jtag_fpga.py status`) | El testbench E2E no ejercita el modo paso a paso junto con el host; el efecto solo aparece al combinar el reloj compuerteado con transacciones JTAG reales. Motivó el rediseño con `cpu_step_adapter` (sección 2.2) |

**Validación de las pruebas.** Además de pasar, las pruebas deben poder fallar. La prueba por mutación (`results.md` §5.3) introduce defectos deliberados en el RTL y comprueba que el conjunto de pruebas los detecta. En la infraestructura de bus se aplicó la misma idea de forma puntual: al desactivar el lock del árbitro, las pruebas de bloqueo fallan.

### 3.3 Limitaciones del flujo

- **Dos simuladores con modelos distintos.** Verilator (dos estados) corre en el CI y Questa (cuatro estados) solo de forma local. Un defecto que solo se manifieste con `X` puede pasar el CI.
- **El CI no sintetiza.** Quartus y SignalTap se ejecutan a mano; el CI solo valida que los reportes versionados indiquen una compilación exitosa.
- **SignalTap observa ventanas cortas.** Con 2K muestras a 50 MHz, cada captura cubre unos 40 µs; para el modo paso a paso se usó el calificador *Transitional*, cuyo eje no es temporal.
- **El servidor simulado no reemplaza la placa.** Valida el protocolo y la lógica del host, pero no los tiempos reales del vJTAG.

---

## 4. Conclusiones

- **DI.** Frente a la FSM dedicada del Sprint 3, el RV32I usa ≈1,8 veces más lógica (1 835 frente a 1 022 ALMs), 7 bloques M10K más para la memoria de instrucciones y 1 para el histograma, y tiene un 28 % menos de Fmax (60,4 frente a 83,7 MHz, ambos sobre los 50 MHz requeridos). Para la misma tarea, binarizar, necesita ≈7 veces más ciclos. A cambio, ejecuta un algoritmo definido por software: el histograma se agregó sin modificar el hardware, y el mismo diseño puede ejecutar otros algoritmos.
- **Camino crítico.** El camino reportado (16,691 ns, 65 % de interconexión) va desde un puerto de lectura del banco de registros, a través de la ALU, el árbitro y el router, hasta la habilitación de escritura de una M10K. Es estructural, porque ninguna instrucción lo recorre completo, pero un `sw` real comparte unos 12 ns de ese retardo, de modo que la frecuencia funcional no sería mucho mayor. La causa es que la dirección de datos sale sin registrar de la ALU; registrar esa salida (*ALUOut*) es la mejora más directa, a costa de un ciclo más por acceso a memoria.
- **Instrumentación.** SignalTap agrega un tercio de la lógica y reduce la Fmax un 3 %, por lo que las métricas del sistema se tomaron sin él.
- **HI.** El flujo combina simulación rápida en CI (cocotb + Verilator), simulación de cuatro estados (Questa), análisis estático (Timing Analyzer) y validación en hardware (SignalTap). Cada nivel detectó defectos que los demás no podían ver; en particular, la ejecución en placa reveló el problema del paso a paso original, que motivó el rediseño con `cpu_step_adapter`. La prueba por mutación confirma que las pruebas son capaces de fallar.

---

## 5. Declaración de uso de herramientas de IA

Los dos integrantes del equipo utilizaron Claude (Anthropic), con los modelos Claude Opus 5.5 y Claude Sonnet 5.5, mediante Claude Code, como asistente sobre el repositorio. Se empleó para proponer diseños, modificar código, pruebas y documentos, ejecutar verificaciones y contrastar cifras y figuras con los reportes.

### 5.1 Reglas dadas a la herramienta

Entre las reglas dadas a la herramienta, las relativas al control de los cambios fueron:

- No modificar código sin presentar antes el diseño completo y recibir aprobación explícita.
- No hacer commits ni push: los realiza el equipo. La herramienta puede proponer los comandos y los mensajes.

### 5.2 Prompts relacionados con commits y resultados

| Prompt | Resultado |
|---|---|
| "empieza a contrastar" | Comparación de las cifras documentadas con los reportes de Quartus, los conteos de pruebas y el resumen de Questa |
| "sugiere mensages de commit para los cambios hechos hasta el momento" | Propuesta de los comandos y del mensaje de commit, ejecutados por el equipo |

### 5.3 Salidas rechazadas o corregidas

1. **Ventana de la figura 3.** La herramienta propuso capturar de 707 080 a 707 320 ns afirmando que la ventana contenía las primeras lecturas de datos de la ejecución con stalls, sin comprobar qué mostraba. Al capturar no aparecían cursores y la revisión de la traza mostró que `stall_inject` no coincidía con esas lecturas. Se sustituyó por la ventana de 852 000 a 852 420 ns, verificada en la traza.
2. **Números mágicos.** La herramienta señaló como riesgo los literales de `top_level.sv` y de las pruebas de la ALU. El equipo cuestionó la observación; al revisar los archivos se concluyó que estaban justificados y se retiró.
3. **Limpieza del repositorio.** La herramienta recomendó borrar archivos sobrantes en `sprint0` y `sprint2`. El equipo lo rechazó por el riesgo de ejecutar el CI de sprints antiguos cerca de la entrega y solo eliminó el script suelto de la raíz.
