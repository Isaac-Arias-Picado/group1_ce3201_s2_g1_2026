# Resultados de Pruebas: Sprint 4 (Avances 2 y 3)

**Proyecto:** Microcontrolador RV32I para Cálculo de Histograma y Binarización
**Curso:** CE-3201 Taller de Diseño Digital
**Equipo:** Grupo 1
**Avance:** 2 (integración del RV32I con árbitro y M10K, simulación de instrucciones y del sistema) y 3 (síntesis, carga en placa y validación con SignalTap)
**Fecha:** Noviembre 2026

---

## 1. Objetivo y alcance

Este informe presenta los resultados de la verificación del microcontrolador RV32I multiciclo con arquitectura Harvard, integrado con un árbitro de tres managers, un enrutador MMIO, cuatro memorias M10K y los registros de control. Los objetivos son:

1. Comprobar las 28 instrucciones del conjunto RV32I con el testbench oficial del docente, ejecutado sobre las fuentes del equipo.
2. Comprobar el sistema completo con el firmware real: histograma y binarización exactos, con y sin stalls, y reinicio con `start`.
3. Comprobar los escenarios de interacción entre el host y el CPU por el bus compartido.
4. Establecer un modelo de ciclos del firmware y contrastarlo con la simulación.
5. Evaluar si las propias pruebas detectan fallos (validación por mutación y revisión de ondas).

6. Sintetizar el sistema en la DE10-Standard, comprobar la temporización y ejecutar el firmware en placa con el host Python, con captura en SignalTap (Avance 3, sección 9).

---

## 2. Resumen de resultados

| Categoría | Suite | Pruebas | Aprobadas | Falladas |
|---|---|---|---|---|
| Testbench oficial del docente (AC 1, AC 10) | `tests/rv32i_prof` sobre `rv32i_cpu` | 29 | 29 | 0 |
| Unitarias Cocotb | `alu` | 5 | 5 | 0 |
| Unitarias Cocotb | `bus_arbiter` | 9 | 9 | 0 |
| Unitarias Cocotb | `control_unit` | 5 | 5 | 0 |
| Unitarias Cocotb | `mmio_router` | 3 | 3 | 0 |
| Unitarias Cocotb | `ram_m10k` | 6 | 6 | 0 |
| Unitarias Cocotb | `rv32i_cpu` | 2 | 2 | 0 |
| Sistema E2E (AC 7, AC 11) | `e2e` | 4 | 4 | 0 |
| Modo paso a paso (Avance 3) | `step_clock` | 10 | 10 | 0 |
| Displays HEX en decimal (AC 8, Avance 3) | `hex_display` | 5 | 5 | 0 |
| Selección de HEX: índice o estado y PC (AC 4, Avance 3) | `hex_view` | 4 | 4 | 0 |
| **Total Cocotb** | | **82** | **82** | **0** |
| Sistema con colisiones host/CPU (Questa) | `tests/sv/tb_system_top.sv` | 17 | 17 | 0 |
| Validación por mutación | `tests/mutation/mutate_check.py` | 11 mutaciones | 11 detectadas | 0 sobrevivientes |
| Lint Verilator `-Wall` | `make -C sprint4/tests/cocotb lint` | n. a. | sin advertencias | n. a. |
| Síntesis y temporización (Avance 3) | Quartus Prime Lite 25.1, `5CSXFC6D6F31C6` | n. a. | sin violaciones de setup, hold, recovery ni removal | n. a. |
| Sistema en placa (AC 9, Avance 3) | `run_system.py` sobre la DE10-Standard | 1 corrida | histograma e imagen exactos | 0 |

Las suites Cocotb y el lint se ejecutan con un solo comando, el mismo que corre el CI (`gatekeeper.yml`; [ejecución más reciente en Actions](https://github.com/Isaac-Arias-Picado/group1_ce3201_s2_g1_2026/actions/runs/44409199641)):

```
make -C sprint4/tests/cocotb
```

Todas las suites Cocotb se ejecutaron con Verilator. En la corrida del 22 de noviembre de 2026 (Verilator 5.036 local) el `make` completo terminó con código 0: 82 de 82 pruebas Cocotb aprobadas, lint `-Wall` sin advertencias, 17 de 17 en Questa con el resumen consistente con las fuentes (`parse_logs.py --verify`) y 11 de 11 mutaciones detectadas.

El objetivo `rv32i_prof` de ese Makefile compila el testbench del docente contra las fuentes del equipo (`alu_types_pkg`, `cpu_pkg`, `register_nb`, `regfile_32`, `alu`, `control_unit`, `datapath`, `rv32i_cpu`) y no contra el CPU de referencia (`mock_rv32i_cpu.sv`) que el testbench usa por defecto.

---

## 3. Fundamento y metodología

### 3.1 Arquitectura bajo prueba

El CPU ejecuta cada instrucción mediante una máquina de estados de 11 estados (`FETCH`, `DECODE`, `MEM_ADR`, `MEM_READ`, `MEM_WB`, `MEM_WRITE`, `EXECUTE`, `ALU_WB`, `BRANCH`, `JUMP`, `LUI`). Tiene un bus de instrucciones y un bus de datos independientes, ambos con handshake `valid/ready`: mientras `ready = 0` el maestro mantiene congelados `addr`, `wdata` y `we`. El árbitro concede el bus con prioridad vJTAG > datos > instrucciones y retiene la concesión (*lock*) hasta que termina la transacción en curso.

La RAM M10K se modela con lectura síncrona: `rdata` se registra en el flanco y `ready` se activa un ciclo después de `valid` en las lecturas (`rd_done`). Las escrituras y los registros de control responden en el mismo ciclo. Esta diferencia de latencia determina el número de ciclos de cada clase de instrucción.

### 3.2 Estrategia de verificación

| Nivel | Herramienta | Qué se verifica |
|---|---|---|
| Módulo | Cocotb (Verilator) | ALU, árbitro, unidad de control, enrutador, RAM, CPU aislado |
| Conjunto de instrucciones | Testbench del docente (Cocotb + Verilator) | Las 28 instrucciones y la decodificación ilegal |
| Sistema, exactitud | Cocotb E2E con firmware real | Histograma y binarización contra `numpy`, con y sin stalls |
| Sistema, interacción de buses | Questa (`tb_system_top.sv`) | Colisiones host/CPU, protección de IMEM, reinicio |
| Calidad de las pruebas | Mutación y ondas | Que las pruebas fallen cuando el diseño está mal |

Todas las suites Cocotb usan Verilator; la simulación a nivel de sistema se hace con Questa.

### 3.3 Modelo de ciclos del firmware

Se define el costo de cada clase de instrucción en ciclos de reloj, sin stalls y con el host inactivo, a partir de los estados que recorre la FSM y de la latencia de la memoria destino:

| Clase | Estados recorridos | Ciclos (`c`) |
|---|---|---|
| ALU (R e I) | FETCH (2), DECODE, EXECUTE, ALU_WB | 5 |
| `lui` | FETCH (2), DECODE, LUI | 4 |
| Salto condicional | FETCH (2), DECODE, BRANCH | 4 |
| `jal` | FETCH (2), DECODE, JUMP | 4 |
| `lw` a RAM | FETCH (2), DECODE, MEM_ADR, MEM_READ (2), MEM_WB | 7 |
| `lw` a registros de control | FETCH (2), DECODE, MEM_ADR, MEM_READ (1), MEM_WB | 6 |
| `sw` | FETCH (2), DECODE, MEM_ADR, MEM_WRITE | 5 |

El firmware (`firmware.s`) tiene tres etapas. Con `N` píxeles y `n_h` píxeles iguales o mayores al umbral, el conteo de instrucciones por etapa da:

```
T_prologo = 5·c_lui + 2·c_load_ctrl + 3·c_alu
T_A       = 256 · (2·c_alu + c_store + c_branch)
T_B       = c_alu + N · (5·c_alu + 2·c_load_ram + 2·c_store + c_branch)
T_C       = c_alu + N · (4·c_alu + c_load_ram + c_store + 2·c_branch) + n_h · c_alu
T_cierre  = c_alu + c_store
T         = T_prologo + T_A + T_B + T_C + T_cierre
```

Con los valores de la tabla: `T_prologo = 47`, `T_A = 4 864`, `T_B = 5 + 53·N`, `T_C = 5 + 40·N + 5·n_h` y `T_cierre = 10`. El término `n_h` aparece porque `addi x15, x0, 255` solo se ejecuta cuando `pixel >= THRESHOLD`.

El CPI promedio se obtiene como `CPI = T / I`, donde `I` es el número de instrucciones ejecutadas. Esta expresión se valida de forma teórica (derivación de los estados de la tabla anterior a partir de `control_unit.sv` y `ram_m10k.sv`) y de forma experimental (sección 5.4).

---

## 4. Testbench del docente: las 28 instrucciones

Simulador: Verilator 5.051 (el de CI) y Cocotb 2.0.1; las corridas locales con Verilator 5.036 dieron los mismos resultados. Top: `rv32i_cpu` (interfaz Harvard `imem_*` / `dmem_*`, los 13 puertos del README del testbench; `dbg_pc` y `dbg_state` son salidas adicionales que el testbench no usa). La compilación no reporta advertencias de Verilator.

| Grupo | Instrucciones | Resultado | Tiempo simulado por prueba |
|---|---|---|---|
| Tipo R | `add sub and or xor sll srl sra slt sltu` | 10/10 | 296 ns |
| Tipo I (ALU) | `addi andi ori xori slli srli srai slti sltiu` | 9/9 | 236 ns |
| Tipo B | `beq bne blt bge` | 4/4 | 216 ns |
| Tipo J e I (saltos) | `jal jalr` | 2/2 | 216 ns |
| Tipo U | `lui` | 1/1 | 166 ns |
| Memoria | `lw sw` | 2/2 | 266 ns y 236 ns |
| Decodificación ilegal | `illegal` | 1/1 | 76 ns |

```
** TESTS=29 PASS=29 FAIL=0 SKIP=0               7124.03    0.09      81156.44  **
cocotb/test_dashboard.py ..............................   30 passed
```

Las dos líneas de la salida miden cosas distintas. La primera es el resumen de Cocotb: 29 pruebas de la suite del docente, todas aprobadas. La segunda es el resumen de pytest sobre `test_dashboard.py`, que reporta 30 porque suma los 29 casos parametrizados (`test_cocotb_case`, uno por cada prueba de Cocotb, leídos de `results.xml`) y un caso adicional, `test_functional_instruction_coverage`, que solo verifica que exista `coverage.json` y que la lista de instrucciones cubiertas esté completa. Por eso la cifra de pruebas del docente es 29 y no 30. El tiempo de 0.10 s de pytest corresponde únicamente a la lectura de esos archivos: la simulación ya ocurrió en la fase de Cocotb.

El tablero (`results/dashboard_cpu.html`) reporta 29 de 29 bins de cobertura de instrucción (28 instrucciones y la decodificación ilegal).

### 4.1 Revisión por formas de onda

Un resultado aprobado según los mensajes del testbench no basta para afirmar que el CPU se comporta como se diseñó. Por ello se generó la traza VCD de la suite completa (`make -C sprint4/tests/cocotb rv32i_prof VERILATOR_TRACE=1`) y se convirtió a WLF con `vcd2wlf` para visualizarla en Questa con `wave_rv32i_cpu.do`. Este archivo asigna un color por grupo de señales (reloj y reset en blanco y rojo, FSM y PC en dorado y cian, bus de instrucciones en verde, bus de datos en naranja, ALU en magenta), muestra los estados de la FSM y los opcodes por nombre, y coloca cursores en el fin del reset y en el fin de la primera instrucción.

![Primera prueba de la suite del docente: reset, FETCH, DECODE, EXECUTE y ALU_WB](assets/ondas/prof_primera_instruccion.png)

*Figura 1. Primera prueba de la suite (0 a 300 ns). Cursores en 30 ns (fin del reset) y 100 ns (fin de la primera instrucción).*

De la traza se extraen los siguientes hechos, que coinciden con el diseño:

- El reset se libera a los 30 ns y la FSM permanece en `FETCH` hasta que el testbench responde `imem_ready`; en la primera prueba la secuencia de estados es `FETCH`, `DECODE` (70 ns), `EXECUTE` (80 ns) y `ALU_WB` (90 ns), y el PC pasa de `0x0` a `0x4` a los 100 ns.
- Una instrucción de ALU recorre cuatro estados después de la espera del fetch, lo que corresponde a la fila "ALU" de la tabla de la sección 3.3.
- El PC avanza exactamente cuando termina cada instrucción y se mantiene constante mientras `ready = 0`.
- En el almacenamiento a memoria (PC `0xC`) la FSM recorre `MEM_ADR` y `MEM_WRITE` (270 ns); `dmem_valid` se mantiene en 1 hasta que el testbench responde `dmem_ready` a los 290 ns.
- `illegal_instruction` permanece en 0 durante toda la suite y solo sube a los 7 123 ns, en la última prueba (decodificación ilegal).

---

## 5. Simulación del sistema completo

### 5.1 Pruebas E2E con Cocotb

El testbench `tests/cocotb/e2e/tb_top.sv` instancia `system_top` completo: CPU, árbitro de tres managers, enrutador MMIO, cuatro RAM M10K y registros de control, LEDR y HEX. Ejecuta `firmware_pure.hex` sobre una imagen reducida generada por `img_gen.py`.

**Configuración común:**
- Imagen: 64 píxeles aleatorios (semilla 42), `img_reduced.hex`.
- `IMG_SIZE = 64`, `THRESHOLD = 128`.
- Referencia externa (`img_expected.json`): `numpy.bincount` para el histograma y `(img >= 128) * 255` para la binarización.
- Los dos archivos se generan antes de simular (objetivo `gen_image`) y no se versionan.

**`test_e2e_basic` (sin stalls)**

| Verificación | Resultado |
|---|---|
| `done_flag` | 1 |
| `illegal_instruction` | 0 |
| Ciclos hasta `done` | 11 067 |
| `HIST[0..255]` contra la referencia | 0 discrepancias |
| `IMG_OUT[0..63]` contra la referencia | 0 discrepancias |

**`test_e2e_with_stalls` (retención de instrucciones bajo stall)**

`stall_inject` fuerza `ready = 0` durante 2 ciclos de cada 7 mientras el bus lo tiene el CPU, tanto en el bus de instrucciones como en el de datos. El host vJTAG nunca recibe stall.

| Verificación | Resultado |
|---|---|
| `done_flag` | 1 |
| `illegal_instruction` | 0 |
| Ciclos hasta `done` | 12 891 (+1 824 ciclos, +16,5 % respecto a la ejecución sin stalls) |
| `HIST[0..255]` contra la referencia | 0 discrepancias |
| `IMG_OUT[0..63]` contra la referencia | 0 discrepancias |

Un resultado exacto con stalls en ambos buses indica que ninguna instrucción se pierde ni se repite. El incremento de 16,5 % no se modela de forma analítica: depende de la fracción de ciclos en que el CPU tiene la concesión del bus, y se reporta como medición.

**`test_e2e_restart` (AC 7: `start`, `done` y protección)**

| Verificación | Resultado |
|---|---|
| Primera ejecución (`THRESHOLD = 128`) | resultados exactos |
| Tras el segundo `start`: `done_flag` y `busy_flag` | 0 y 1 |
| `start` escrito a mitad de la segunda ejecución | ignorado (la duración no aumenta) |
| Segunda ejecución (`THRESHOLD = 64`) | resultados exactos con el nuevo umbral |

La segunda ejecución solo produce la binarización correcta con el nuevo umbral si el firmware vuelve a correr desde `PC = 0x0000_0000`. Dura 11 119 ciclos frente a 11 067 de la primera: los 52 ciclos adicionales corresponden a la escritura de `start` del host a mitad de la ejecución, que ocupa el bus. Si ese `start` hubiera reiniciado el CPU, la segunda ejecución habría durado unos 16 600 ciclos (la mitad ya recorrida más una ejecución completa).

```
Done en 11067 ciclos
Done con stalls en 12891 ciclos
test_e2e_restart PASS (1a: 11067 ciclos, 2a: 11119 ciclos)
```

### 5.2 Sistema en Questa: colisiones host/CPU

Simulador: ModelSim - Intel FPGA Edition 2020.1 (Quartus Prime Lite 20.1). Imagen de 256 píxeles cargada por el host a través del bus. El host consulta `STATUS` en un bucle durante toda la ejecución, de modo que compite con el CPU por el bus en cada lectura.

| Verificación | Resultado |
|---|---|
| `STATUS` tras reset | 0 |
| Imagen de entrada escrita y leída por el host | correcta |
| Escritura del host a IMG_OUT (solo lectura para el host) | ignorada |
| Lectura de `0x50008` (no mapeada) | 0 (RAZ) |
| Ejecución 1 (`THRESHOLD = 128`): `STATUS` tras `start` y al final | `busy` = 1 y `done` = 1 |
| Ejecución 1: lecturas de `STATUS` del host durante la ejecución | 13 341 |
| Ejecución 1: histograma y binarización | exactos |
| Escritura del host a IMEM con el CPU corriendo | ignorada (IMEM intacta) |
| Ejecución 2 (segundo `start`, `THRESHOLD = 64`, stalls en ambos buses) | histograma y binarización exactos |
| Ejecución 2: lecturas de `STATUS` del host durante la ejecución | 13 473 |
| `illegal_instruction` en toda la simulación | nunca se activó |

```
# Tests: 17, Errors: 0
# ALL_TESTS_PASSED
```

Resumen versionado (`tests/sv/questa_test_summary.log`):

```
Simulador: ModelSim - Intel FPGA Edition vlog 2020.1
Compilacion/simulacion - Errores: 0
Compilacion/simulacion - Warnings: 0
Testbenches ejecutados: 1/1
Tests totales: 17
SOURCES_SHA256=1dd351e0ebbdba056a50e0c88219f8206baf19c7ccc16bb61ed1788d31636896
ERRORS=0
WARNINGS=0
ALL_TESTS_PASSED
```

El gatekeeper recalcula `SOURCES_SHA256` sobre el RTL, el testbench y el firmware: el resumen solo es válido mientras esas fuentes no cambien.

Las formas de onda de esta simulación se visualizan con `wave_system_top.do`, que agrupa y colorea las señales (reloj y control, CPU, bus de instrucciones, bus de datos, árbitro y host) y coloca cursores en cinco eventos: fin del reset (90 ns), `start` de la ejecución 1 (10 830 ns), `done` de la ejecución 1 (675 370 ns), `start` de la ejecución 2 (706 290 ns) y `done` de la ejecución 2 (1 523 930 ns).

![Inicio de la ejecución 1: start, busy y primeras transacciones](assets/ondas/sistema_inicio_ejecucion.png)

*Figura 2. Sistema completo alrededor del `start` de la ejecución 1 (10 830 ns): `busy` sube en ese instante y el CPU empieza a recorrer FETCH con PC = 0, 4, 8, c, 10, 14.*

![Ejecución 2 con stalls: stall_inject, ready y manager activo](assets/ondas/sistema_stalls.png)

*Figura 3. Ejecución 2 con `stall_inject` activo, a partir del `start` en 706 290 ns: los pulsos de `stall_inject` retrasan el `ready` de los buses del CPU. La ventana abarca unos 3 400 ns, por lo que el detalle de `addr`, `wdata` y `we` constantes durante cada stall se comprueba en las pruebas automáticas (`test_e2e_with_stalls`) y no en esta captura.*

![Colisión entre el host y el CPU: lock del árbitro](assets/ondas/sistema_colision_lock.png)

*Figura 4. Arbitraje entre el host y el CPU al arrancar la ejecución 1 (10 700 a 10 880 ns). Mientras el host mantiene transacciones activas con `vjtag_valid`, el árbitro concede el bus de instrucciones (`manager_activo = MGR_FETCH`) con `lock = 1` y `vjtag_ready` permanece en 0; cuando termina esa transacción, el manager vuelve a `MGR_VJTAG` y `vjtag_ready` sube.*

Nota sobre los cursores de las figuras 2 y 4: al tomar las capturas, algunos cursores de la tabla inferior se desplazaron por un clic dentro de la ventana de ondas. Los eventos válidos son los cinco indicados arriba (90, 10 830, 675 370, 706 290 y 1 523 930 ns); los valores que se leen en la tabla de cursores de esas dos imágenes (por ejemplo 10 618 y 10 739 ns en la figura 4) no corresponden a eventos del sistema y no deben interpretarse como tales.

### 5.3 Validación de las pruebas por mutación

Para comprobar que las pruebas fallan cuando el diseño está mal, el programa `tests/mutation/mutate_check.py` copia el proyecto a un directorio temporal, introduce un defecto puntual en el RTL, ejecuta la suite que debe detectarlo y exige que alguna prueba falle. Se ejecuta con `make -C sprint4/tests/cocotb mutation` y no forma parte de `make all` porque tarda y trabaja sobre una copia.

| Id | Defecto introducido | Suite | Resultado |
|---|---|---|---|
| M01 | `beq` con la condición invertida | `rv32i_prof` | detectada |
| M02 | `bge` con la condición invertida | `rv32i_prof` | detectada |
| M03 | la FSM sale de `FETCH` sin esperar `imem_ready` | `e2e` | detectada |
| M05 | el árbitro no mantiene el lock | `bus_arbiter` | detectada |
| M06 | el CPU accede a la RAM de instrucciones por el bus de datos | `mmio_router` | detectada |
| M07 | el CPU puede escribir `THRESHOLD` | `mmio_router` | detectada |
| M08 | `start` no reinicia el PC | `e2e` | detectada |
| M09 | `start` se acepta con `busy = 1` | `e2e` | detectada |
| M10 | `slt` compara sin signo | `alu` | detectada |
| M11 | `sra` no conserva el signo | `alu` | detectada |
| M12 | el PC avanza mientras una escritura espera `dmem_ready` | `e2e` | detectada |

Se detectaron las 11 mutaciones. El análisis dejó además dos observaciones sobre el diseño y las pruebas:

- **Guardas redundantes.** Eliminar `imem_ready` de la escritura del IR, o `dmem_ready` del registro `dmem_rdata_lat`, no cambia el comportamiento (mutante equivalente), porque la FSM mantiene `ir_write` activo en `FETCH` (y permanece en `MEM_READ`) hasta que llega `ready`, y la última escritura es la válida. Las guardas del datapath son una protección adicional y no una condición necesaria.
- **Alcance del modelo de stall.** `stall_inject` anula `ready` hacia el maestro, pero la RAM sigue recibiendo `valid` y escribe en el primer ciclo. Por ello una FSM que saliera de `MEM_WRITE` sin esperar `dmem_ready` no sería detectada por el E2E con stalls. La prueba cubre la pérdida de instrucciones en `FETCH` y el avance indebido del PC (M03 y M12), pero no la pérdida de una escritura en `MEM_WRITE`. Cubrirlo exigiría que `stall_inject` retenga también `valid` hacia el esclavo.

### 5.4 Contraste del modelo de ciclos con la simulación

La prueba `test_e2e_cycle_model` registra en cada ciclo el estado de la FSM, el PC y la instrucción, divide la traza en instrucciones (cada entrada a `FETCH` abre una nueva) y compara el resultado con el modelo de la sección 3.3 en dos niveles: ciclos de cada instrucción por clase y ciclos acumulados por etapa. Se ejecuta con `N = 16`, `32` y `64` píxeles.

| `N` | `n_h` | Prólogo | Etapa A | Etapa B | Etapa C | Cierre | Total |
|---|---|---|---|---|---|---|---|
| 16 | 9 | 47 | 4 864 | 853 | 690 | 10 | 6 464 |
| 32 | 18 | 47 | 4 864 | 1 701 | 1 375 | 10 | 7 997 |
| 64 | 37 | 47 | 4 864 | 3 397 | 2 750 | 10 | 11 068 |

En las tres ejecuciones los ciclos medidos coinciden exactamente con el modelo, tanto por clase de instrucción como por etapa. El total de 11 068 ciclos para `N = 64` difiere en un ciclo de los 11 067 de la sección 5.1 porque aquel se mide desde la escritura de `start` hasta la lectura de `done_flag`, y este desde el primer `FETCH` hasta el último ciclo de la instrucción que escribe `STATUS`. Con 2 227 instrucciones ejecutadas en `N = 64`, el CPI promedio resulta 4,97.

**Extrapolación a la imagen completa (16 384 píxeles).** Aplicando el modelo validado:

| Caso | Ciclos | Tiempo a 50 MHz |
|---|---|---|
| Todos los píxeles por debajo del umbral (`n_h = 0`) | 1 528 643 | 30,57 ms |
| Todos los píxeles sobre el umbral (`n_h = N`) | 1 610 563 | 32,21 ms |

El costo por píxel es de 53 ciclos en la etapa B y de 40 a 45 ciclos en la etapa C. El valor de 173 ciclos por píxel que se citó en versiones anteriores de este documento resultaba de dividir los 11 067 ciclos totales entre 64 píxeles, lo que incluye el costo fijo de 4 864 ciclos de la etapa A, y por tanto sobrestimaba el costo por píxel y la duración de la imagen completa (3,2 millones de ciclos, 64 ms). La medición en placa del Avance 3 permitirá contrastar este tiempo con el real, incluyendo el efecto de las lecturas de `STATUS` del host.

---

## 6. Defectos detectados y corregidos

### 6.1 Lectura incorrecta de `dmem_rdata` en `MEM_WB` (datapath)

**Síntoma.** `lw x9, 0x10(x8)` (lectura de `IMG_SIZE`) cargaba un valor incorrecto y la etapa B recorría unos 65 536 píxeles sin terminar.

**Causa.** El dato es válido en `MEM_READ` con `dmem_ready = 1`. En `MEM_WB` el CPU ya bajó `dmem_valid`, el árbitro suelta el bus y `dmem_rdata` refleja otra transacción. El banco de registros escribía en `MEM_WB`.

**Corrección.** Un registro `dmem_rdata_lat` muestrea el dato en `MEM_READ`:

```systemverilog
always_ff @(posedge clk or negedge rst_n) begin
    if (!rst_n) dmem_rdata_lat <= 32'b0;
    else if ((current_state == MEM_READ) && dmem_ready)
        dmem_rdata_lat <= dmem_rdata;
end
```

`wb_src = WB_SRC_MEM` selecciona `dmem_rdata_lat`.

### 6.2 Formato `.hex` incompatible con Verilator

`objcopy -O verilog` genera direcciones `@ADDR` y varias palabras por línea, que `$readmemh` de Verilator no carga. `convert_hex.py` produce `firmware_pure.hex` (una palabra por línea) como objetivo del Makefile del firmware.

### 6.3 `mmio_router` no decodificaba `IMG_SIZE` (0x50010)

La decodificación heredada del Sprint 3 cubría `0x50000` a `0x5000F`. Se extendió a `0x50000`-`0x5001F` y `ctrl_wr_allowed` pasó a decidir según el índice del registro de control.

### 6.4 `control_regs` no detectaba el `done` escrito por el firmware

En el Sprint 3 el `done` venía de `custom_logic`. Ahora lo escribe el firmware en `STATUS[1]`:

```systemverilog
assign done_wr = valid && we && (reg_idx == CREG_STATUS) && wdata[STATUS_DONE_BIT];
```

### 6.5 `bne` no ejecutaba la resta en el estado BRANCH (control_unit)

**Síntoma.** Con `funct3 = 001` el decodificador de BRANCH caía en `default` y la ALU sumaba, de modo que `bne` decidía con `rs1 + rs2 == 0`. El firmware solo usa `blt`, por lo que el E2E no lo detectaba.

**Corrección.** `F3_BEQ, F3_BNE: ctrl.alu_op = SUB;`. Lo cubre la prueba `bne` del testbench del docente.

### 6.6 Falso lazo combinacional (`UNOPTFLAT`) a través de `ctrl`

**Síntoma.** Verilator reportaba `UNOPTFLAT` en el E2E: `bus_ready -> d_ready -> ctrl -> alu_src -> dmem_addr -> bus_addr -> mgr_ready`.

**Causa.** `ctrl.ir_write = i_ready` y `ctrl.pc_write = d_ready` hacían que todo el struct `ctrl` dependiera de los `ready`.

**Corrección.** `control_unit` genera `ir_write` y `pc_write` solo a partir del estado. El datapath los combina con el handshake: `ir_reg` se carga con `ctrl.ir_write && imem_ready` y el PC se escribe con `ctrl.pc_write && (!ctrl.mem_write || dmem_ready)`. El comportamiento ciclo a ciclo no cambia.

### 6.7 Periférico LEDR (0x40000) sin registro

El enrutador decodificaba LEDR, pero `system_top` no guardaba el dato. Se agregó un registro de `LEDR_WIDTH` bits (`ledr_out`), legible por host y CPU.

### 6.8 `start` no reiniciaba el PC (AC 7)

**Síntoma.** Después de la primera ejecución, el CPU queda en el bucle final del firmware (`jal x0, stage_halt`) con `cpu_run = 0`. Un segundo `start` solo volvía a habilitar los buses y el CPU seguía en ese bucle: nunca se reprocesaba la imagen.

**Corrección.** `start` y `soft_reset` reinician el CPU durante un ciclo mediante un registro (`cpu_rst_q`), de modo que el PC vuelve a `0x0000_0000`. Además, `start` se ignora con `busy = 1`. Lo cubren `test_e2e_restart` y las mutaciones M08 y M09.

### 6.9 La CPU podía leer la RAM de instrucciones por el bus de datos

El enrutador permitía cualquier lectura, de modo que un `lw` a `0x00000`-`0x01FFF` devolvía el programa. La región es de solo lectura para la CPU y solo a través del bus de instrucciones: por el bus de datos sigue el modelo RAZ/WI (lectura 0, escritura descartada). Lo cubren `test_permisos` y la mutación M06.

### 6.10 Registro fuera de la Tabla 2 (`TIMER_LIMIT`)

El temporizador del Sprint 3 (`hw_timer`, `TIMER_LIMIT` en `0x50008`, `STATUS[2] = timeout`) no forma parte del mapa del proyecto. Se retiró del diseño y `0x50008` queda como dirección no mapeada (RAZ/WI). La protección durante la ejecución la cubren `start` ignorado con `busy = 1` y `CTRL[1] = soft_reset`.

### 6.11 Literales numéricos en el RTL y en las pruebas

Las bases de las regiones MMIO, los anchos de dirección, el ancho de LEDR, el incremento del PC y la máscara de `jalr` aparecían como literales en `mmio_router`, `datapath`, `system_top` y `vjtag_bus_bridge`, y las direcciones y tiempos del E2E como números dentro de las pruebas. Se definieron constantes con nombre en `bus_pkg` (`IMEM_BASE`, `IMG_IN_BASE`, `IMG_OUT_BASE`, `HIST_BASE`, `LEDR_ADDR`, `HEX_ADDR`, `CTRL_BASE`, `LEDR_WIDTH`, la función `region_hit` y los anchos derivados de las dimensiones de memoria) y en `cpu_pkg` (`PC_INCREMENT`, `JALR_ALIGN_MASK`, `IMM_U_SHIFT`), y el decodificador usa los `CREG_*` ya existentes. El comportamiento no cambia: las 72 pruebas Cocotb y las 17 de Questa se mantienen en aprobado, y el E2E conserva el mismo número de ciclos.

### 6.12 Verificación (testbenches y entorno)

| Problema | Corrección |
|---|---|
| `test_lock_datos_vs_vjtag` no levantaba `data_valid` ni `vjtag_valid` (fallaba con `bus_mgr_id = NONE`) | La prueba genera la colisión que declara probar |
| `test_mmio_router` trataba `0x50010` (`IMG_SIZE`) como no mapeado y aceptaba lecturas de la CPU a la RAM de instrucciones por el bus de datos | Casos alineados con el mapa: `IMG_SIZE` mapeado, `0x50008` y `0x50014` son huecos WI, `0x50020` es RAZ, IMEM por datos es RAZ/WI. La decodificación se prueba desde el host. |
| El E2E fallaba en un checkout limpio: `img_reduced.hex` e `img_expected.json` no existían | `sim` depende de `gen_image` |
| `numpy` y `pytest-html` no estaban en el contenedor del CI | Agregados al `Dockerfile` |
| El testbench del docente se corría contra `mock_rv32i_cpu.sv` | Objetivo `rv32i_prof` con las fuentes del equipo, incluido en `make all` |
| `stall_inject` solo afectaba el bus de datos | Ahora afecta `FETCH` y `DATA` |
| Quartus Prime Lite 20.1 rechazaba dos `import` consecutivos en el encabezado de `control_unit` y `datapath`, y el `$readmemh` con un parámetro `string` en `ram_m10k` | Un solo `import cpu_pkg::*, alu_types_pkg::*;` y la inicialización por archivo restringida a simulación (`ifndef ALTERA_RESERVED_QIS`). El comportamiento simulado no cambia |

---

## 7. Firmware: conjunto de instrucciones utilizado

`firmware.s` tiene 38 instrucciones y usa solo `lui`, `lw`, `sw`, `add`, `addi`, `slli`, `blt` y `jal`, todas del subconjunto de 28. Las bases MMIO se cargan con `lui` (AC 2) y los píxeles se acceden con `lw` y `sw`, un píxel por palabra.

```
00000000 <_start>:
   0: 000102b7  lui   x5,  0x10       # IMG_IN  = 0x10000
   4: 00020337  lui   x6,  0x20       # IMG_OUT = 0x20000
   8: 000303b7  lui   x7,  0x30       # HIST    = 0x30000
   c: 00050437  lui   x8,  0x50       # CTRL    = 0x50000
  10: 000408b7  lui   x17, 0x40       # LEDR/HEX = 0x40000
  14: 01042483  lw    x9,  0x10(x8)   # img_size
  18: 00c42503  lw    x10, 0xc(x8)    # threshold
  1c: 00249613  slli  x12, x9, 2      # límite en bytes
  20: 00000593  addi  x11, x0, 0      # i = 0
  ...
```

Etapas: A limpia los 256 contadores; B calcula el histograma y escribe el índice en HEX en cada iteración; C binariza contra `THRESHOLD` y al final escribe `STATUS = 2` (`done`). El costo de cada etapa se analiza en la sección 5.4.

---

## 8. Host Python contra el servidor simulado (AC 9)

Se probó `run_system.py` contra `mock_jtag_server.py` (ver `testplan.md`, sección 6.4). La imagen de prueba es `test.jpeg`, redimensionada a 128 × 128.

| # | Caso | Resultado | Evidencia |
|---|---|---|---|
| H1 | Normal, `TH = 128` | histograma e imagen exactos | ![](assets/host/casonormal.png) ![](assets/host/resultado_mock.png) |
| H2 | CPU sin respuesta | `hang` tras 5 s, código 1 | ![](assets/host/casohang.png) |
| H3 | `TH = 0` y `TH = 255` | aprobado en ambos | ![](assets/host/casoth0_mock.png) ![](assets/host/casoth255_mock.png) |
| H4 | Firmware con formato `@` | rechazado antes de conectar | ![](assets/host/casofirmware.png) |

**Análisis.**
- **Caso límite `P = TH` (H3, `TH = 255`).** La salida es negra excepto un píxel blanco, que corresponde al bin 255 del histograma. El resultado es consistente con una comparación `>=`, como exige el enunciado; con `>` ese píxel resultaría negro.
- **Coherencia entre salidas (H1).** La línea del umbral sobre el histograma separa exactamente las regiones negras y blancas de la imagen binarizada.
- **Límite de tiempo del script (H2).** El hardware no implementa `TIMER_LIMIT` (`0x50008` es RAZ/WI, ver 6.10); `--max-wait` protege al script cuando el CPU no termina (por ejemplo, firmware sin cargar) y el host puede abortar con `CTRL[1] = soft_reset`.
- **Tiempos.** Con el servidor simulado, la carga de 16 384 píxeles tarda unos 0,2 s. Este valor no es representativo del hardware, donde cada comando pasa por el USB-Blaster; los tiempos medidos en placa se presentan en la sección 9.3.

---

## 9. Síntesis y temporización

Los reportes de `sprint4/output_files/` corresponden a la compilación completa del sistema integrado (`top_level` con vJTAG, puente, `system_top`, paso a paso y `hex_display`) con Quartus Prime Lite 25.1 (build 1129), para el dispositivo `5CSXFC6D6F31C6` (Cyclone V SoC de la DE10-Standard). El flujo terminó con estado `Successful` y la restricción de reloj es `CLOCK_50` a 20 ns (`top_level.sdc`). Los reportes se generaron sin la instancia de SignalTap de la sección 9.4 a propósito: al compilar con SignalTap la herramienta agrega lógica y memoria de captura que no pertenecen al diseño. Las cifras corresponden, por tanto, solo al diseño. El `.qsf` versionado tiene SignalTap activo (`ENABLE_SIGNALTAP`); para reproducir estas cifras hay que desactivarlo.

### 9.1 Recursos

| Recurso | Uso | Disponible | Porcentaje |
|---|---|---|---|
| ALMs | 1 705 | 41 910 | 4 % |
| Registros | 2 022 | n. a. | n. a. |
| Bits de memoria de bloque | 1 122 304 | 5 662 720 | 20 % |
| Bloques M10K | 136 | 553 | 25 % |
| Bloques DSP | 0 | 112 | 0 % |
| PLL | 0 | 15 | 0 % |
| Pines | 67 | 499 | 13 % |

- **Memorias.** Los 1 122 304 bits coinciden exactamente con la suma de las cuatro memorias del sistema: IMEM (2 048 × 32 = 65 536), IMG_IN y IMG_OUT (16 384 × 32 = 524 288 cada una) e HIST (256 × 32 = 8 192). Los bits de MLAB son cero, de modo que la herramienta infirió las cuatro como M10K y no como lógica.
- **Lógica.** Con 1 705 ALMs y 2 022 registros, el sistema ocupa el 4 % del dispositivo. El banco de registros (x0 es constante, así que son 31 registros de 32 bits) aporta 992 bits de estado, por lo que una parte importante de los registros corresponde a ese banco. No se separó la contribución individual de la ALU, de los multiplexores del bus y del decodificador de direcciones: el reporte de ajuste no la desglosa por módulo en esta corrida.
- **Bloques sin uso.** No se emplean bloques DSP: la ALU no tiene multiplicador, porque RV32I base no incluye la extensión M. Tampoco se emplean PLL, pues todo el sistema funciona con el reloj de 50 MHz de la placa.

### 9.2 Temporización

| Modelo | Fmax `CLOCK_50` | Fmax `altera_reserved_tck` | Setup `CLOCK_50` | Hold `CLOCK_50` |
|---|---|---|---|---|
| Lento, 1100 mV, 85 C | 61,00 MHz | 68,25 MHz | +3,607 ns | +0,374 ns |
| Lento, 1100 mV, 0 C | 61,97 MHz | 70,61 MHz | +3,862 ns | +0,388 ns |

- **Holguras en el peor caso (todos los modelos):** setup +3,607 ns, hold +0,172 ns (modelo rápido), recovery +13,083 ns, removal +0,263 ns y ancho mínimo de pulso +8,429 ns. Ninguna es negativa, por lo que no hay violaciones de temporización.
- **Margen sobre 50 MHz.** Con un periodo de 20 ns y una holgura de setup de 3,607 ns, el camino más largo del dominio `CLOCK_50` mide unos 16,4 ns, equivalente a 61,0 MHz (22 % por encima de la frecuencia de trabajo). El tiempo de la imagen completa de la sección 5.4 (30,6 a 32,2 ms) se calculó a 50 MHz y no depende de este margen.
- **Reloj del JTAG.** Quartus crea `altera_reserved_tck` (30 MHz, 33,333 ns) y el Fmax de ese dominio es 68,25 MHz. Los cruces entre `altera_reserved_tck` y `CLOCK_50` se declararon asíncronos en el SDC y se resuelven con el puente de toggles de `vjtag_bus_bridge`; por eso no se cuentan como caminos temporizados entre relojes.
- **Camino crítico.** El reporte de temporización entrega los resúmenes por reloj y no el detalle del camino, por lo que no se identificó el par de registros que limita la frecuencia. Los candidatos planteados desde el diseño (comparación de `zero` hacia el PC, o la ruta del árbitro y el decodificador del enrutador hacia `ready`) quedan sin confirmar; para el análisis de atributos de la entrega final se extraerá con `report_timing` en TimeQuest.

Las cifras de Quartus Prime Lite 20.1 obtenidas durante el desarrollo (1 706 ALMs, Fmax de 59,44 MHz) son consistentes con las de 25.1 (1 705 ALMs, 61,00 MHz) y no se usan como resultado oficial.

### 9.3 Ejecución en placa (AC 9)

Se programó la DE10-Standard con el `.sof` de la compilación anterior, se aplicó reset con `KEY[0]` y se ejecutó `run_system.py` con la misma imagen de prueba `test.jpeg` (128 × 128) y `TH = 128`. La salida completa del host está en `assets/placa/salida_run_system.txt`.

| Paso | Resultado |
|---|---|
| Verificación de CPU inactivo | correcta |
| Carga de firmware | 38 de 38 instrucciones, verificación de muestra correcta |
| Carga de imagen | 16 384 de 16 384 palabras en 8,0 s, verificación de muestra correcta |
| Ejecución | `done` detectado a los 0,11 s |
| Descarga | histograma 256 de 256 y salida 16 384 de 16 384 |
| Validación | `PASS`: histograma e imagen de salida exactos |

![Entrada, salida binarizada e histograma obtenidos en placa](assets/placa/resultado_placa.png)

*Figura 9.1. Resultado de la ejecución en placa: imagen de entrada, binarización con `TH = 128` e histograma calculado por el RV32I. La línea punteada marca el umbral.*

![Displays HEX con 016383 al terminar](assets/placa/prueba_final_imagen.jpg)

*Figura 9.2. Placa al terminar la ejecución: HEX0 a HEX5 muestran `016383` (último índice de píxel, 128 × 128 − 1) y los 10 LEDR están encendidos.*

![Displays HEX en 000000 tras el reset](assets/placa/prueba_reset.jpg)

*Figura 9.3. Placa después del reset con `KEY[0]`: los seis displays vuelven a `000000`.*

**Análisis.**
- **Exactitud.** El host compara en NumPy el histograma y la imagen descargados contra el cálculo de referencia y los resultados son exactos, igual que con el servidor simulado de la sección 8.
- **Índice en HEX.** El valor final `016383` coincide con el último índice de píxel (`16 384 − 1`) y confirma la conversión a decimal de `hex_display` en hardware real.
- **Tiempos.** La ejecución del CPU toma de 30,6 a 32,2 ms según el modelo de la sección 5.4; el host mide 0,11 s porque sondea `STATUS` por JTAG y su resolución es de décimas de segundo, de modo que la cifra es una cota superior del tiempo de ejecución y no una medición del CPU. La carga de la imagen (8,0 s) es unas 70 veces mayor que la ejecución y la domina el USB-Blaster, no el CPU; la descarga se hace por el mismo canal. Este cociente se estima con los tiempos anteriores y no se midió por separado.

### 9.4 Validación con SignalTap (AC 12)

El archivo `sprint4/quartus/top_level.stp` captura a 50 MHz (`CLOCK_50`) las señales `current_state` de la FSM de control, `pc_reg`, `ir_reg`, `imem_valid`/`imem_ready`, `dmem_valid`/`dmem_ready`, `cpu_run`, `done_flag`, la salida del paso a paso (`advance`) y el pulso del detector de flancos de `KEY[1]`. Las capturas son del sistema ejecutando el firmware en la placa.

Los estados se leen con la codificación de `cpu_pkg` (`0h` FETCH, `1h` DECODE, `2h` MEM_ADR, `3h` MEM_READ, `4h` MEM_WB, `5h` MEM_WRITE, `6h` EXECUTE, `7h` ALU_WB, `8h` BRANCH, `9h` JUMP, `Ah` LUI).

| Captura | Qué se observa |
|---|---|
| ![](assets/signaltap/captura1_arranque.png) | Arranque: `cpu_run` sube y la FSM recorre `0h`, `1h`, `Ah` para `lui x5` (`000102B7`) con `PC = 0x0`, luego `00020337` con `PC = 0x4` y `000303B7` con `PC = 0x8`. `imem_valid` se mantiene en alto hasta que `imem_ready` sube y la instrucción siguiente entra a `ir_reg` después de eso. |
| ![](assets/signaltap/captura1_lw.png) | Acceso a datos: para `lw x9, 0x10(x8)` (`01042483`, `PC = 0x14`) la FSM pasa por `2h`, `3h`, `4h` y `dmem_valid` y `dmem_ready` se activan en el estado de lectura. |
| ![](assets/signaltap/captura2_done.png) | Fin de ejecución: la FSM pasa por `6h`, `7h`, `0h`, `1h`, `2h` y `5h`; en `5h` (`sw x16, 4(x8)`, `ir_reg = 01042223`, la escritura de `STATUS.done`) sube `done_flag`, `pc_reg` pasa de `0x90` a `0x94` y `cpu_run` baja un ciclo después. |
| ![](assets/signaltap/captura3_paso_a_paso.png) | Con `SW[0] = 1` (paso a paso). Secuencia inicial `0h`, `1h`, `Ah` repetida para `000102B7`, `00020337`, `000303B7`, `00050437` y `000408B7`, con `PC` de `0x0` a `0x14` en pasos de 4. |
| ![](assets/signaltap/captura3b_pulso.png) | Con `SW[0] = 1`. Una pulsación de `KEY[1]`: `pulse_out` y `advance` se activan durante exactamente un ciclo y, en ese ciclo, la FSM pasa de `7h` a `0h` y `pc_reg` de `0x28` a `0x2C`. |
| ![](assets/signaltap/captura3_10_pulsaciones.png) | Con `SW[0] = 1`. Prueba de diez pulsaciones: ventana con una instrucción de salto (`ir_reg = FF05CAE3`, estado `8h` BRANCH) entre `addi` (`00458593`) y `add` (`00B386B3`); `pc_reg` pasa de `0x30` a `0x34` y luego retrocede a `0x28`, como corresponde a un salto hacia atrás tomado. |

**Análisis.**
- **Handshake.** En las capturas de arranque y de acceso a datos el estado de FETCH y de memoria se sostiene hasta que `imem_ready` o `dmem_ready` suben, que es el comportamiento de congelamiento del protocolo de bus.
- **Fin de ejecución.** `done_flag` sube cuando el firmware escribe `STATUS` y `cpu_run` baja un ciclo después: el CPU se detiene por `done`, como exige el enunciado.
- **Paso a paso (AC 4).** Un pulso de `KEY[1]` genera un único ciclo de `advance` y la FSM avanza una sola transición en ese ciclo.
- **Disparo y pulso.** Las capturas de paso a paso se dispararon con `cpu_run` y las transiciones de `pc_reg`; en ese momento `pulse_out` ya había bajado, por lo que el pulso de `KEY[1]` solo se aprecia en la captura de una pulsación (`captura3b_pulso`).
- **Alcance.** Las capturas cubren ventanas cortas del arranque, del acceso a datos, del fin, de un salto y del paso a paso, no toda la ejecución de unos 1,5 millones de ciclos.

---

## 10. Limitaciones y trabajo futuro

| Limitación | Trabajo futuro |
|---|---|
| La simulación usa `firmware_pure.hex` (formato convertido) | En hardware real, Questa consume el `.hex` original de `objcopy` |
| `stall_inject` es solo de simulación, afecta `FETCH` y `DATA` y no retiene `valid` hacia el esclavo | En producción, `stall_inject = 1'b0`; ampliar el modelo para cubrir la pérdida de una escritura (sección 5.3) |
| El CI no vuelve a correr Questa: solo audita el resumen local mediante el hash de las fuentes | Volver a correr `tests/sv` y `parse_logs.py` cada vez que cambie el RTL, el testbench o el firmware |
| Varios commits del 15 de noviembre comparten la misma marca de tiempo: el trabajo se desarrolló en local y, para facilitar la revisión, se dividió en commits temáticos que se publicaron en un solo push. La suite oficial del docente entró en uno de ellos (`03df0f9`); antes existían pruebas unitarias por módulo | En el Avance 3, cada bloque nuevo se integra con sus pruebas en el mismo pull request |
| Las formas de onda cubren una ejecución representativa y no todas las pruebas | Ampliar con las ondas de la prueba de reinicio; la ejecución en placa ya se capturó con SignalTap (sección 9.4) |
| Los reportes de síntesis de `output_files/` excluyen la instancia de SignalTap, por lo que no incluyen su costo en recursos | Si se desea, recompilar con el `.stp` y cuantificar la diferencia de ALMs, M10K y Fmax |
| No se identificó el camino crítico de `CLOCK_50` (los reportes solo traen resúmenes por reloj) | Extraerlo con `report_timing` en la entrega final |
| La medición en placa fue una sola corrida con una imagen y `TH = 128`; el tiempo de ejecución del CPU no se midió por separado (el host sondea con resolución de décimas de segundo) | Medir el tiempo de ejecución con un contador o con SignalTap entre `cpu_run` y `done_flag` |
| Si el host aborta por `--max-wait`, no distingue píxeles no procesados de píxeles negros (la RAM de salida conserva ceros) | Que el firmware publique el progreso de la etapa C en HEX (`0x40004`, legible por el host) y que el host rellene con blanco lo no procesado. No se modificó el firmware en este avance |

---

## 11. Reproducción

```
# Todo (unitarias, docente, E2E y paso a paso), igual que el CI
make -C sprint4/tests/cocotb

# Solo el testbench del docente sobre las fuentes del equipo
make -C sprint4/tests/cocotb rv32i_prof

# Traza del testbench del docente (genera tests/rv32i_prof/dump.vcd)
make -C sprint4/tests/cocotb rv32i_prof VERILATOR_TRACE=1

# Solo el E2E (regenera la imagen de prueba y verifica el modelo de ciclos)
make -C sprint4/tests/cocotb e2e

# Validación por mutación (opcional, trabaja sobre una copia)
make -C sprint4/tests/cocotb mutation

# Questa: simulación, resumen y formas de onda (desde sprint4/tests/sv)
vsim -c -do run_questa.do -l transcript.log
python parse_logs.py transcript.log
vsim -view system_top.wlf -do wave_system_top.do

# Ondas del testbench del docente en Questa (desde sprint4/tests/sv)
vcd2wlf ../rv32i_prof/dump.vcd rv32i_prof.wlf
vsim -view rv32i_prof.wlf -do wave_rv32i_cpu.do
```

Artefactos generados (no versionados): `tests/rv32i_prof/results/dashboard_cpu.html`, `tests/rv32i_prof/results/coverage.json`, `tests/rv32i_prof/dump.vcd`, `tests/cocotb/*/results.xml` y `tests/sv/*.wlf`.

---

## 12. Conclusiones

- El RV32I multiciclo Harvard aprueba el testbench oficial del docente (29 de 29) con las fuentes del equipo, sin advertencias de Verilator, y la traza confirma la secuencia de estados prevista para cada clase de instrucción.
- El sistema integrado ejecuta el firmware y produce histograma y binarización exactos, con y sin stalls en ambos buses, y vuelve a ejecutar desde `PC = 0` con cada `start`.
- El modelo de ciclos del firmware coincide exactamente con la simulación para `N = 16`, `32` y `64`. La extrapolación a la imagen completa da entre 1,53 y 1,61 millones de ciclos (30,6 a 32,2 ms a 50 MHz), valores que corrigen la estimación previa de 3,2 millones de ciclos.
- Las pruebas detectan los 11 defectos inyectados. La validación por mutación expuso dos guardas redundantes del datapath y una limitación del modelo de stall, documentadas en la sección 5.3.
- Las 82 pruebas de Cocotb, las 17 de Questa y el lint se ejecutan con comandos reproducibles.
- El sistema sintetizado en Quartus Prime Lite 25.1 usa 1 705 ALMs (4 %), 136 bloques M10K (1 122 304 bits, 20 %) y ningún DSP ni PLL, y cumple temporización a 50 MHz con holgura de setup de +3,607 ns y Fmax de 61,0 MHz en el peor modelo.
- En la DE10-Standard, `run_system.py` cargó el firmware y la imagen por vJTAG, el CPU llegó a `done` y el histograma y la imagen binarizada descargados coinciden exactamente con la referencia; los displays muestran `016383` al terminar y `000000` tras el reset.
- Las capturas de SignalTap confirman el arranque, un acceso a datos, el fin por `done` y el avance de un ciclo por pulsación de `KEY[1]`. El análisis de atributos (DI y HI) y el camino crítico quedan para la entrega final.
