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

Las cifras del proyecto final corresponden a la compilación **sin** la instancia de SignalTap (ver `results.md` §9). El detalle del camino crítico (sección 2.4) se extrajo de la compilación con SignalTap; la sección 2.7 explica por qué el camino no cambia.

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
| ALMs | `.fit.rpt` | 1 022 (2 %) | 1 705 (4 %) | +683 (+67 %) |
| ALUTs combinacionales | `.map.rpt` | 1 210 | 2 080 | +870 (+72 %) |
| Registros | `.fit.rpt` | 1 801 | 2 022 | +221 (+12 %) |
| Registros | `.map.rpt` | 1 752 | 1 722 | −30 (−2 %) |
| Bloques DSP | `.fit.rpt` | 0 | 0 | — |
| Pines | `.fit.rpt` | 67 | 67 | — |

**Lógica combinacional (+67 % en ALMs, +72 % en ALUTs).** El crecimiento viene del procesador. La FSM del Sprint 3 ejecutaba una sola operación fija por píxel; el RV32I necesita:

- el decodificador de la unidad de control para 28 instrucciones,
- los generadores de inmediatos de cinco formatos (I, S, B, U, J),
- los multiplexores de operandos de la ALU y de escritura al banco de registros,
- la ALU completa, incluido un desplazador de 32 bits (SLL, SRL, SRA),
- la lógica de decisión de saltos y el cálculo del siguiente PC.

Dos módulos del proyecto final no son parte del procesador y también suman lógica: `hex_display` (conversión binario a BCD para mostrar el índice en decimal, inexistente en el Sprint 3) y `step_clock` (modo paso a paso, AC 4). Los reportes no desglosan los ALMs por módulo, de modo que su contribución no se separó.

**Registros (+12 % en el ajuste, −2 % en la síntesis).** La cantidad casi no cambia porque el banco de 32 registros (992 bits) ya existía en el Sprint 3 como subordinado del bus; en el proyecto final pasó al interior del CPU. Lo nuevo es el PC, el IR y el registro del dato leído (96 bits). La diferencia entre síntesis y ajuste se debe a registros duplicados por el Fitter para reducir el fanout.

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

- **65 536 bits (8 M10K): el costo de la programabilidad.** Es la memoria de instrucciones, que la FSM no necesitaba porque su algoritmo estaba fijo en hardware.
- **8 192 bits: funcionalidad nueva.** Es el arreglo del histograma, que el Sprint 3 no calculaba.

### 2.4 Frecuencia máxima y camino crítico

| Métrica (`CLOCK_50`) | Sprint 3 | Proyecto final |
|---|---|---|
| Fmax, modelo lento 85 °C | 83,67 MHz | 61,00 MHz |
| Fmax, modelo lento 0 °C | 85,18 MHz | 61,97 MHz |
| Holgura de setup, lento 85 °C | +8,048 ns | +3,607 ns |
| Holgura de hold, lento 85 °C | +0,325 ns | +0,374 ns |
| Margen sobre 50 MHz | 67 % | 22 % |

Los dos diseños cumplen la restricción de 50 MHz sin holguras negativas, pero el RV32I pierde un 27 % de Fmax.

**Camino crítico del proyecto final.** Se extrajo con:

```tcl
report_timing -setup -npaths 1 -detail full_path -to_clock CLOCK_50 -file camino_critico.txt
```

El reporte completo está en [`assets/timing/camino_critico.txt`](assets/timing/camino_critico.txt).

| Propiedad | Valor |
|---|---|
| Origen | `rv32i_cpu|datapath|ir_reg[3]` |
| Destino | `rv32i_cpu|datapath|ir_reg[18]` |
| Retardo de datos | 15,995 ns |
| Niveles lógicos | 13 |
| Interconexión / celdas | 12,445 ns (78 %) / 3,550 ns (22 %) |
| Skew de reloj | −0,462 ns |

| # | Tramo | Nodos del reporte | Tiempo acumulado | Retardo del tramo |
|---|---|---|---|---|
| 0 | Salida del registro de origen | `ir_reg[3]` (fanout 43) | 3,822 ns | — |
| 1 | Unidad de control: comparación del opcode | `u_cu|Equal0~0` | 5,453 ns | 1,631 ns |
| 2 | Datapath: inmediato y selección de operandos | `Mux23~0`, `Mux30~0`, `Mux30~2` | 8,087 ns | 2,634 ns |
| 3 | ALU: desplazador y selección del resultado | `u_alu|ShiftRight1~9`, `Selector29~2`, `Selector29~7` | 12,612 ns | 4,525 ns |
| 4 | Árbitro: multiplexor de dirección del bus | `u_arb|Selector29~1` (fanout 282) | 12,895 ns | 0,283 ns |
| 5 | Router: decodificación y selección de `rdata` | `u_router|Equal5~*`, `target.T_HEX~1`, `mgr_rdata[18]~51` | 17,841 ns | 4,946 ns |
| 6 | Llegada al registro de destino | `ir_reg[18]|asdata` | 19,817 ns | 1,976 ns |

**Interpretación.**

1. **El camino atraviesa medio sistema en un ciclo.** Un bit del IR determina, en la unidad de control y en los multiplexores del datapath, los operandos de la ALU. La ALU calcula la dirección de datos (`dmem_addr = alu_result`, sin registrar). El árbitro la coloca en el bus y el router la decodifica para seleccionar el `rdata` que vuelve como instrucción al IR.
2. **Es un camino estructural, no funcional.** El IR solo se carga en el estado FETCH, cuando el árbitro le da el bus al manager de fetch y la dirección del bus es el PC. La salida de la ALU solo llega al bus en los estados de memoria, donde el IR no se carga. El análisis estático de tiempo no conoce la FSM y cuenta el camino de todos modos, por lo que la frecuencia funcional podría ser mayor que la reportada; demostrarlo exigiría restricciones de falso camino o multiciclo que no se agregaron.
3. **La causa de fondo es el bus compartido.** El fetch y los datos comparten árbitro y router (decisión heredada del Sprint 3, documentada en `architecture.md`), así que el hardware conecta la dirección de datos con la ruta de lectura de instrucciones a través del mismo multiplexor. La FSM del Sprint 3 no tenía un camino equivalente: no calculaba direcciones con una ALU de propósito general ni leía instrucciones del bus.
4. **El enrutamiento domina el retardo.** El 78 % del retardo es interconexión: el camino cruza el dispositivo entre las columnas X34 y X46 y pasa por nodos de fanout alto (282 en el árbitro, 67 en un multiplexor del datapath). Optimizar la lógica por sí sola mejoraría poco; la ganancia está en cortar el camino con registros.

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
| Lógica | ≈1,7 veces más ALMs |
| Memoria | +8 M10K para instrucciones (+6 % de bloques) |
| Frecuencia | −27 % de Fmax (ambos cumplen 50 MHz) |
| Desempeño | ≈7 veces más ciclos para la binarización |
| Flexibilidad | El histograma se agregó escribiendo firmware, sin cambiar el hardware |

El procesador paga en los tres ejes físicos a cambio de flexibilidad. Agregar el histograma a la FSM habría exigido rediseñar la máquina de estados, volver a verificarla y volver a sintetizar; en el RV32I fue escribir la etapa B de `firmware.s`, y el mismo hardware puede ejecutar cualquier otro algoritmo que quepa en 2 048 instrucciones.

La elección depende del contexto:

- **Acelerador dedicado:** conviene cuando el algoritmo es fijo y el desempeño o el área son críticos.
- **Procesador:** conviene cuando el algoritmo puede cambiar, cuando hay varias tareas o cuando el tiempo de desarrollo pesa más que los ciclos por dato.

**Mejoras posibles del RV32I.** El análisis del camino crítico sugiere tres opciones. No se implementaron ni se cuantificaron: al cortar un camino, otro pasa a ser el crítico, de modo que la nueva Fmax solo se conoce volviendo a sintetizar.

| Mejora | Qué corta | Costo |
|---|---|---|
| Registrar la salida de la ALU (registro *ALUOut* del multiciclo de Harris & Harris) | Tramos 1 a 3 (unidad de control, multiplexores y ALU) | 32 registros; los accesos `lw`/`sw` toman un ciclo más |
| Registrar `rdata` en el router o en el CPU | Tramo 5 (router) | Un ciclo más de latencia por lectura |
| Ruta de fetch directa a la memoria de instrucciones, sin árbitro ni router | El camino estructural completo | Un puerto adicional en la IMEM y lógica de permisos para el host |

### 2.7 Costo de la instrumentación con SignalTap

La compilación con la instancia de SignalTap usada en la validación física (AC 12) permite medir el costo del instrumento de depuración:

| Recurso | Sin SignalTap | Con SignalTap | Costo de SignalTap |
|---|---|---|---|
| ALMs | 1 705 | 2 268 | +563 (+33 %) |
| Registros | 2 022 | 3 579 | +1 557 (+77 %) |
| Bits de memoria de bloque | 1 122 304 | 1 280 000 | +157 696 |
| Bloques M10K | 136 | 152 | +16 |
| Fmax `CLOCK_50` (lento 85 °C) | 61,00 MHz | 60,14 MHz | −0,86 MHz |

Los 157 696 bits y los 16 bloques coinciden con lo que reporta el *Instance Manager* de SignalTap para su búfer de 2K muestras. La instrumentación agrega un tercio de la lógica del diseño, lo que justifica tomar las métricas del sistema sin ella. El camino crítico es el mismo en las dos compilaciones (de `ir_reg[3]` a `ir_reg[18]`); solo cambia la holgura (+3,607 ns sin SignalTap y +3,373 ns con él) porque la instancia modifica la ubicación de la lógica en el dispositivo.

### 2.8 Limitaciones de la comparación

- **Versiones distintas de Quartus** (20.1 en el Sprint 3, 25.1 en el proyecto final). Los algoritmos de síntesis y ajuste cambian entre versiones, por lo que las diferencias pequeñas no son concluyentes.
- **Los diseños no hacen la misma tarea.** El Sprint 3 no calcula el histograma; la comparación de desempeño se normalizó a la binarización.
- **Módulos ajenos al procesamiento.** `hex_display` y `step_clock` existen solo en el proyecto final y aumentan su área.
- **Sin desglose por módulo.** Los reportes no separan los ALMs por jerarquía, por lo que la atribución del crecimiento al CPU se basa en el análisis del RTL y no en una medición directa.

---

## 3. Atributo HI: justificación de las herramientas

### 3.1 Herramientas y criterio de elección

| Herramienta | Uso en el proyecto | Por qué se eligió | Limitación |
|---|---|---|---|
| **cocotb + Verilator** | Pruebas unitarias por módulo, testbench del docente (28 instrucciones), pruebas E2E y CI | Verilator compila el RTL a C++ y es el simulador abierto más rápido; corre en el devcontainer y en GitHub Actions. cocotb permite escribir los modelos de referencia en Python (NumPy) | Simulador de dos estados: no modela `X` ni `Z`, por lo que no detecta lógica sin inicializar |
| **Questa** | Simulación del sistema con colisiones host/CPU, formas de onda `.wlf` y scripts `.do` | Simulador de cuatro estados exigido por el curso; propaga `X` y revela registros sin inicializar y lecturas fuera de tiempo | Requiere licencia y Windows; no forma parte del CI |
| **Verible + `check_line_style.py`** | Lint de estilo y de `case` sin `default` en cada PR | Detecta inferencia de latches y violaciones de estilo antes de sintetizar | Solo verifica reglas de estilo, no funcionalidad |
| **GitHub Actions + devcontainer (Docker)** | Gatekeeper de cada PR: lint, pruebas cocotb, testbench del docente y validación de artefactos | El CI ejecuta el mismo entorno que las máquinas locales; ningún cambio entra a `dev` sin pasar las pruebas | Solo herramientas abiertas; Quartus y Questa quedan fuera |
| **Toolchain GNU RISC-V** | Ensamblado de `firmware.s` a `firmware.hex` | Ensamblador estándar: traduce las pseudoinstrucciones (`li`, `j`, `ble`…) a las 28 instrucciones nativas | Requiere convertir el formato de `objcopy` al de `$readmemh` |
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
| Fetch abortado de un ciclo tras `done`, por la latencia de un ciclo del registro `cpu_run` | SignalTap (`results.md` §9.4) | Ninguna prueba de simulación verificaba los ciclos posteriores a `done` |
| Camino crítico estructural a través del árbitro y el router | Timing Analyzer (sección 2.4) | Es una propiedad física del circuito, invisible en simulación funcional |

**Validación de las pruebas.** Además de pasar, las pruebas deben poder fallar. La prueba por mutación (`results.md` §5.3) introduce defectos deliberados en el RTL y comprueba que el conjunto de pruebas los detecta. En la infraestructura de bus se aplicó la misma idea de forma puntual: al desactivar el lock del árbitro, las pruebas de bloqueo fallan.

### 3.3 Limitaciones del flujo

- **Dos simuladores con modelos distintos.** Verilator (dos estados) corre en el CI y Questa (cuatro estados) solo de forma local. Un defecto que solo se manifieste con `X` puede pasar el CI.
- **El CI no sintetiza.** Quartus y SignalTap se ejecutan a mano; el CI solo valida que los reportes versionados indiquen una compilación exitosa.
- **SignalTap observa ventanas cortas.** Con 2K muestras a 50 MHz, cada captura cubre unos 40 µs; para el modo paso a paso se usó el calificador *Transitional*, cuyo eje no es temporal.
- **El servidor simulado no reemplaza la placa.** Valida el protocolo y la lógica del host, pero no los tiempos reales del vJTAG.

---

## 4. Conclusiones

- **DI.** Frente a la FSM dedicada del Sprint 3, el RV32I usa ≈1,7 veces más lógica, 8 bloques M10K más para la memoria de instrucciones, tiene un 27 % menos de Fmax (61,0 frente a 83,7 MHz, ambos sobre los 50 MHz requeridos) y necesita ≈7 veces más ciclos para binarizar. A cambio, ejecuta un algoritmo definido por software: el histograma se agregó sin modificar el hardware. El camino crítico (15,995 ns, 78 % de interconexión) atraviesa la unidad de control, la ALU, el árbitro y el router en un solo ciclo como consecuencia del bus compartido; registrar la salida de la ALU o separar la ruta de fetch son las mejoras más directas.
- **HI.** El flujo combina simulación rápida en CI (cocotb + Verilator), simulación de cuatro estados (Questa), análisis estático (Timing Analyzer) y validación en hardware (SignalTap). Cada nivel detectó defectos que los demás no podían ver, y la prueba por mutación confirma que las pruebas son capaces de fallar.
