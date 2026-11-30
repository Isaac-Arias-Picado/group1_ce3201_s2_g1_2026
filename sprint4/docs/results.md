# Resultados: Sprint 4

**Proyecto:** Microcontrolador RV32I para cálculo de histograma y binarización
**Curso:** CE-3201 Taller de Diseño Digital, Grupo 1
**Fecha:** noviembre de 2026

---

## 1. Objetivo y alcance

Se reportan los resultados de verificación y de implementación física del microcontrolador RV32I multiciclo Harvard, integrado con un árbitro de tres managers, un enrutador MMIO, cuatro memorias M10K y los registros de control. Los objetivos son:

1. Comprobar las 28 instrucciones con el testbench del docente, ejecutado sobre las fuentes del equipo.
2. Comprobar el sistema completo con el firmware real: histograma y binarización exactos, con y sin stalls, y reinicio con `start`.
3. Comprobar la interacción entre el host y el CPU por el bus compartido.
4. Establecer un modelo de ciclos del firmware y contrastarlo con la simulación.
5. Evaluar si las pruebas detectan fallos (mutación y formas de onda).
6. Sintetizar el sistema en la DE10-Standard, comprobar la temporización y ejecutar el firmware en placa con captura en SignalTap.

---

## 2. Resumen de resultados

| Categoría | Suite | Pruebas | Aprobadas |
|---|---|---|---|
| Testbench del docente (AC 1, AC 10) | `tests/rv32i_prof` sobre `rv32i_cpu` | 29 | 29 |
| Unitarias Cocotb | `alu` | 5 | 5 |
| Unitarias Cocotb | `bus_arbiter` | 9 | 9 |
| Unitarias Cocotb | `control_unit` | 5 | 5 |
| Unitarias Cocotb | `mmio_router` | 3 | 3 |
| Unitarias Cocotb | `ram_m10k` | 6 | 6 |
| Unitarias Cocotb | `rv32i_cpu` | 2 | 2 |
| Sistema E2E (AC 7, AC 11) | `e2e` | 5 | 5 |
| Modo paso a paso (AC 4) | `step_clock` | 15 | 15 |
| HEX en decimal (AC 8) | `hex_display` | 5 | 5 |
| Selección de HEX: índice o estado y PC (AC 4) | `hex_view` | 4 | 4 |
| **Total Cocotb** | | **88** | **88** |
| Sistema con colisiones host/CPU (Questa) | `tests/sv/tb_system_top.sv` | 17 | 17 |
| Validación por mutación | `tests/mutation/mutate_check.py` | 12 mutaciones | 12 detectadas |
| Lint Verilator `-Wall` | `make -C sprint4/tests/cocotb lint` | n. a. | sin advertencias |
| Síntesis y temporización | Quartus Prime Lite 25.1, `5CSXFC6D6F31C6` | n. a. | sin violaciones |
| Sistema en placa (AC 9) | `run_system.py` sobre la DE10-Standard | 1 corrida | histograma e imagen exactos |
| Paso a paso en placa (AC 4) | `consola.py` sobre la DE10-Standard (sección 9.5) | 1 prueba | acceso del host y escritura en la pulsación prevista |

Un solo comando ejecuta las suites Cocotb y el lint, el mismo que corre el CI (`gatekeeper.yml`; [ejecución en Actions](https://github.com/Isaac-Arias-Picado/group1_ce3201_s2_g1_2026/actions/runs/46325869597)):

```
make -C sprint4/tests/cocotb
```

En las corridas del 29 de noviembre de 2026, `make` (Verilator 5.036 local) terminó con código 0, con 88 de 88 pruebas y el lint sin advertencias, y se detectaron las 12 mutaciones. Ese mismo día Questa Altera Starter FPGA Edition 2025.2 aprobó 17 de 17, con el resumen consistente con las fuentes (`parse_logs.py --verify`).

---

## 3. Fundamento

### 3.1 Arquitectura bajo prueba

El CPU ejecuta cada instrucción con una FSM de 11 estados (`FETCH`, `DECODE`, `MEM_ADR`, `MEM_READ`, `MEM_WB`, `MEM_WRITE`, `EXECUTE`, `ALU_WB`, `BRANCH`, `JUMP`, `LUI`). Tiene un bus de instrucciones y un bus de datos independientes, ambos con handshake `valid/ready`: mientras `ready = 0` el maestro mantiene `addr`, `wdata` y `we`. El árbitro concede el bus con prioridad vJTAG > datos > instrucciones y retiene la concesión hasta que termina la transacción en curso.

La RAM M10K tiene lectura síncrona: `rdata` se registra en el flanco y `ready` sube un ciclo después de `valid` en las lecturas. Las escrituras y los registros de control responden en el mismo ciclo. Esa diferencia de latencia fija el número de ciclos de cada clase de instrucción.

### 3.2 Estrategia de verificación

| Nivel | Herramienta | Qué se verifica |
|---|---|---|
| Módulo | Cocotb (Verilator) | ALU, árbitro, unidad de control, enrutador, RAM, CPU aislado, selector de reloj, displays HEX y su selección |
| Conjunto de instrucciones | Testbench del docente | Las 28 instrucciones y la decodificación ilegal |
| Sistema, exactitud | Cocotb E2E con firmware real | Histograma y binarización contra `numpy`, con y sin stalls |
| Sistema, interacción de buses | Questa (`tb_system_top.sv`) | Colisiones host/CPU, protección de IMEM, reinicio |
| Calidad de las pruebas | Mutación y formas de onda | Que las pruebas fallen cuando el diseño está mal |

### 3.3 Modelo de ciclos del firmware

El costo de cada clase de instrucción se deduce de los estados que recorre la FSM y de la latencia de la memoria destino (sin stalls y con el host inactivo):

| Clase | Estados recorridos | Ciclos (`c`) |
|---|---|---|
| ALU (R e I) | FETCH (2), DECODE, EXECUTE, ALU_WB | 5 |
| `lui` | FETCH (2), DECODE, LUI | 4 |
| Salto condicional | FETCH (2), DECODE, BRANCH | 4 |
| `jal` | FETCH (2), DECODE, JUMP | 4 |
| `lw` a RAM | FETCH (2), DECODE, MEM_ADR, MEM_READ (2), MEM_WB | 7 |
| `lw` a registros de control | FETCH (2), DECODE, MEM_ADR, MEM_READ (1), MEM_WB | 6 |
| `sw` | FETCH (2), DECODE, MEM_ADR, MEM_WRITE | 5 |

Con `N` píxeles y `n_h` píxeles iguales o mayores al umbral, el conteo de instrucciones de `firmware.s` por etapa da:

```
T_prologo = 5·c_lui + 2·c_load_ctrl + 3·c_alu
T_A       = 256 · (2·c_alu + c_store + c_branch)
T_B       = c_alu + N · (5·c_alu + 2·c_load_ram + 2·c_store + c_branch)
T_C       = c_alu + N · (4·c_alu + c_load_ram + c_store + 2·c_branch) + n_h · c_alu
T_cierre  = c_alu + c_store
T         = T_prologo + T_A + T_B + T_C + T_cierre
```

Con los valores de la tabla: `T_prologo = 47`, `T_A = 4 864`, `T_B = 5 + 53·N`, `T_C = 5 + 40·N + 5·n_h` y `T_cierre = 10`. El término `n_h` aparece porque `addi x15, x0, 255` solo se ejecuta cuando `pixel >= THRESHOLD`. El modelo se valida de forma experimental en la sección 5.4.

---

## 4. Testbench del docente: las 28 instrucciones

Simulador: Verilator 5.051 (el del CI) y Cocotb 2.0.1; las corridas locales con Verilator 5.036 dieron los mismos resultados. Top: `rv32i_cpu` (los 13 puertos del README del testbench; `dbg_pc` y `dbg_state` son salidas adicionales que el testbench no usa).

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

La primera línea es el resumen de Cocotb (29 pruebas). La segunda es el de pytest sobre `test_dashboard.py`, que suma los 29 casos y uno adicional, `test_functional_instruction_coverage`, que solo verifica que `coverage.json` exista y esté completo. El tablero (`results/dashboard_cpu.html`) reporta 29 de 29 bins de cobertura de instrucción.

### 4.1 Revisión por formas de onda

Para no depender solo de los mensajes del testbench, se generó la traza VCD de la suite (`make -C sprint4/tests/cocotb rv32i_prof VERILATOR_TRACE=1`), se convirtió a WLF con `vcd2wlf` y se visualizó en Questa con `wave_rv32i_cpu.do`. Este archivo asigna un color por grupo de señales (reloj y reset, FSM y PC, bus de instrucciones, bus de datos, ALU), y muestra los estados y los opcodes por nombre. Las capturas de esta sección y de la 5.2 se tomaron en Questa Altera Starter FPGA Edition 2025.2 con los scripts `wave_marcas_*.do`, que cargan el script base y colocan cursores con nombre en los eventos de cada figura. La figura 1 usa `wave_marcas_instruccion.do`.

![Primera prueba de la suite del docente: reset, FETCH, DECODE, EXECUTE y ALU_WB](assets/ondas/prof_primera_instruccion.png)

*Figura 1. Primera prueba de la suite (0 a 300 ns): del fin del reset hasta la primera escritura en memoria.*

| Cursor | Tiempo | Evento y valores |
|---|---|---|
| `fin reset` | 25 ns | `reset` baja; la FSM está en `FETCH` con `PC = 0` e `imem_valid = 1` |
| `handshake fetch` | 60 ns | `imem_ready = 1` con `imem_rdata = f5300093` (`addi x1, x0, -173`) |
| `a DECODE` | 65 ns | El `IR` captura `f5300093` y la FSM pasa a `DECODE` |
| `PC avanza` | 95 ns | Termina la instrucción: `PC = 0x4` y la FSM vuelve a `FETCH` |
| `espera escritura` | 265 ns | `MEM_WRITE` con `dmem_valid = dmem_we = 1`, `dmem_ready = 0`, `dmem_addr = 0x100` y `dmem_wdata = ffffff80` |
| `ready datos` | 290 ns | `dmem_ready = 1`; la dirección y el dato se mantuvieron durante la espera |

Entre los cursores, a los 195 ns, la ALU suma `ffffff53 + 0000002d = ffffff80` (-173 + 45 = -128), el valor que después se escribe en memoria.

De la traza se obtiene:

- El reset se libera a los 25 ns y la FSM permanece en `FETCH` hasta que el testbench responde `imem_ready`. La secuencia es `FETCH`, `DECODE` (65 ns), `EXECUTE` (75 ns) y `ALU_WB` (85 ns), y el PC pasa de `0x0` a `0x4` a los 95 ns.
- Una instrucción de ALU recorre cuatro estados después de la espera del fetch, lo que corresponde a la fila "ALU" de la sección 3.3.
- El PC se mantiene constante mientras `ready = 0`.
- En el almacenamiento (PC `0xC`) la FSM recorre `MEM_ADR` (255 ns) y `MEM_WRITE` (265 ns); `dmem_valid` se mantiene en 1 hasta que el testbench responde `dmem_ready` a los 290 ns.
- `illegal_instruction` permanece en 0 durante toda la suite y sube solo a los 7 123 ns, en la última prueba.

---

## 5. Simulación del sistema completo

### 5.1 Pruebas E2E con Cocotb

`tests/cocotb/e2e/tb_top.sv` instancia `system_top` completo y ejecuta `firmware_pure.hex` sobre una imagen reducida de 64 píxeles aleatorios (semilla 42), con `IMG_SIZE = 64` y `THRESHOLD = 128`. La referencia (`img_expected.json`) usa `numpy.bincount` para el histograma y `(img >= 128) * 255` para la binarización; ambos archivos se generan antes de simular y no se versionan.

| Prueba | Condición | Resultado |
|---|---|---|
| `test_e2e_basic` | Sin stalls | `done_flag = 1`, `illegal_instruction = 0`, 11 067 ciclos, 0 discrepancias en `HIST` e `IMG_OUT` |
| `test_e2e_with_stalls` | `ready = 0` durante 2 de cada 7 ciclos en ambos buses del CPU; el host nunca recibe stall | 12 891 ciclos (+1 824, +16,5 %), 0 discrepancias |
| `test_e2e_restart` | Segundo `start` con `THRESHOLD = 64`, y un `start` a mitad de la ejecución | Resultados exactos con el nuevo umbral; el `start` con `busy = 1` se ignora |
| `test_e2e_sin_histograma` | `firmware_sin_hist_pure.hex` | 3 112 ciclos, binarización exacta e histograma sin escrituras |
| `test_e2e_cycle_model` | `N` = 16, 32 y 64 | Ver sección 5.4 |

Un resultado exacto con stalls en ambos buses indica que ninguna instrucción se pierde ni se repite. El incremento de 16,5 % depende de la fracción de ciclos en que el CPU tiene la concesión del bus; se reporta como medición y no se modela.

En `test_e2e_restart` la segunda ejecución dura 11 119 ciclos frente a 11 067 de la primera. Los 52 ciclos adicionales corresponden a la escritura de `start` del host a mitad de la ejecución, que ocupa el bus. Si ese `start` hubiera reiniciado el CPU, la ejecución habría durado unos 16 600 ciclos.

### 5.2 Sistema en Questa: colisiones host/CPU

Simulador: Questa Altera Starter FPGA Edition 2025.2. Imagen de 256 píxeles cargada por el host por el bus. El host consulta `STATUS` en un bucle durante toda la ejecución, de modo que compite con el CPU por el bus en cada lectura.

| Verificación | Resultado |
|---|---|
| `STATUS` tras reset | 0 |
| Imagen de entrada escrita y leída por el host | correcta |
| Escritura del host a IMG_OUT (solo lectura para el host) | ignorada |
| Lectura de `0x50008` (no mapeada) | 0 (RAZ) |
| Ejecución 1 (`THRESHOLD = 128`) | `busy` = 1 tras `start`, `done` = 1 al final; 13 341 lecturas de `STATUS` del host durante la ejecución; histograma y binarización exactos |
| Escritura del host a IMEM con el CPU corriendo | ignorada (IMEM intacta) |
| Ejecución 2 (`THRESHOLD = 64`, stalls en ambos buses) | histograma y binarización exactos; 13 473 lecturas de `STATUS` |
| `illegal_instruction` en toda la simulación | nunca se activó |

Resumen versionado (`tests/sv/questa_test_summary.log`):

```
Simulador: Questa Altera Starter FPGA Edition-64 vlog 2025.2
Compilacion/simulacion - Errores: 0
Compilacion/simulacion - Warnings: 0
Testbenches ejecutados: 1/1
Tests totales: 17
SOURCES_SHA256=8d995028347f265d67c5b1226f1547cad762792ae4adaddc764a81b89880552c
ERRORS=0
WARNINGS=0
ALL_TESTS_PASSED
```

El CI recalcula `SOURCES_SHA256` sobre el RTL, el testbench y el firmware: el resumen solo es válido mientras esas fuentes no cambien.

`wave_system_top.do` agrupa y colorea las señales (reloj y control, CPU, bus de instrucciones, bus de datos, árbitro y host). Las figuras 2 a 5 parten de ese script y cada una usa su `wave_marcas_*.do`.

![Inicio de la ejecución 1: start, busy y primeras transacciones](assets/ondas/sistema_inicio_ejecucion.png)

*Figura 2. Inicio de la ejecución 1 (10 790 a 11 470 ns): `start`, primer fetch y primer acceso a datos (`wave_marcas_inicio.do`).*

| Cursor | Tiempo | Evento y valores |
|---|---|---|
| `start` | 10 830 ns | Sube `busy`; `PC = 0` e `IR = 0` |
| `handshake fetch` | 10 850 ns | `imem_ready = 1` y `lock = 1`; el host tiene `vjtag_valid = 0` |
| `a DECODE` | 10 870 ns | El `IR` captura `000102b7` y la FSM pasa a `DECODE` |
| `handshake datos` | 11 410 ns | `lw` (`IR = 01042483`, `PC = 0x14`) lee `IMG_SIZE` (`dmem_addr = 0x50010`, `dmem_we = 0`) con `dmem_valid = dmem_ready = 1` |
| `fin lw IMG_SIZE` | 11 450 ns | Baja `dmem_valid` y termina la lectura |

Entre `a DECODE` y `handshake datos`, el `PC` avanza de `0x0` a `0x14` y el `IR` muestra los cinco `lui` que cargan las direcciones base. Entre 11 420 y 11 440 ns, `dmem_ready` baja mientras el host usa el bus.

![Ejecución 2 con stalls: stall_inject, ready y manager activo](assets/ondas/sistema_stalls.png)

*Figura 3. Ejecución 2 con `stall_inject`: incremento del contador 7 del histograma (`0x3001c`), entre 852 000 y 852 420 ns (`wave_marcas_stall.do`).*

| Cursor | Tiempo | Evento y valores |
|---|---|---|
| `stall en lectura` | 852 050 ns | `stall_inject = 1` en `MEM_READ` (`lw`, `IR = 0007a803`, `PC = 0x50`, `dmem_addr = 0x3001c`) con `dmem_ready = 0` |
| `ready lectura` | 852 110 ns | `dmem_ready = 1`; la FSM pasa a `MEM_WB` a los 852 130 ns |
| `espera escritura` | 852 330 ns | `MEM_WRITE` (`sw`, `IR = 0107a023`, `PC = 0x58`) con `stall_inject = 1`, `dmem_we = 1`, `dmem_wdata = 1` y `dmem_ready = 0` |
| `ready escritura` | 852 370 ns | `dmem_ready = 1`; la dirección, el dato y `dmem_we` se mantuvieron durante la espera. A los 852 390 ns, `FETCH` con `PC = 0x5c` |

Entre los dos accesos se ejecuta `addi` (`IR = 00180813`), que incrementa el contador leído. El host también compite por el bus (`manager_activo` pasa por `MGR_VJTAG` antes de `MGR_DATA`), de modo que la espera no se debe solo al stall. La columna de valores corresponde al cursor de 852 370 ns.

![Colisión entre el host y el CPU: lock del árbitro](assets/ondas/sistema_colision_lock.png)

*Figura 4. Arbitraje entre el host y el CPU al arrancar la ejecución 1 (10 655 a 10 890 ns, `wave_marcas_lock.do`).*

| Cursor | Tiempo | Evento y valores |
|---|---|---|
| `start` | 10 830 ns | Sube `busy` |
| `grant fetch` | 10 840 ns | El host baja `vjtag_valid` y el árbitro concede `MGR_FETCH` |
| `lock` | 10 850 ns | Sube `lock` y llega `imem_ready` |
| `host espera` | 10 860 ns | El host vuelve a pedir el bus y `vjtag_ready` permanece en 0, pese a su mayor prioridad |
| `fin fetch` | 10 870 ns | Termina el fetch (`IR = 000102b7`, `DECODE`), vuelve `MGR_VJTAG` y sube `vjtag_ready` |

![Fin de la ejecución 1: escritura de STATUS, done y busy](assets/ondas/sistema_done.png)

*Figura 5. Fin de la ejecución 1 (675 270 a 675 430 ns): el firmware escribe `STATUS` y el sistema pasa a `done` (`wave_marcas_done.do`).*

| Cursor | Tiempo | Evento y valores |
|---|---|---|
| `sw STATUS` | 675 330 ns | `MEM_WRITE` (`IR = 01042223`, `PC = 0x90`, `dmem_addr = 0x50004`, `dmem_wdata = 2`) con `dmem_valid = dmem_ready = 1` |
| `host toma el bus` | 675 340 ns | El árbitro pasa a `MGR_VJTAG` y baja `dmem_ready` |
| `ready STATUS` | 675 360 ns | El árbitro vuelve a `MGR_DATA` y `dmem_ready = 1` |
| `sube done` | 675 370 ns | Sube `done`; `PC = 0x94` con `imem_valid = 1` e `imem_ready = 0` |
| `baja busy` | 675 390 ns | Baja `busy` y la ejecución termina |

### 5.3 Validación de las pruebas por mutación

`tests/mutation/mutate_check.py` copia el proyecto a un directorio temporal, introduce un defecto puntual en el RTL, ejecuta la suite que debe detectarlo y exige que alguna prueba falle. Se ejecuta con `make -C sprint4/tests/cocotb mutation` y no forma parte de `make all` porque tarda y trabaja sobre una copia.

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
| M13 | `cpu_step_adapter` no retiene la respuesta del bus | `step_clock` | detectada |

La numeración no incluye un M04. El análisis dejó dos observaciones:

- Eliminar `imem_ready` de la escritura del IR, o `dmem_ready` del registro `dmem_rdata_lat`, no cambia el comportamiento (mutante equivalente), porque la FSM mantiene `ir_write` en `FETCH` y permanece en `MEM_READ` hasta que llega `ready`. Esas guardas son una protección adicional y no una condición necesaria.
- `stall_inject` anula `ready` hacia el maestro, pero la RAM sigue recibiendo `valid` y escribe en el primer ciclo. Una FSM que saliera de `MEM_WRITE` sin esperar `dmem_ready` no sería detectada por el E2E con stalls. La prueba cubre la pérdida de instrucciones en `FETCH` y el avance indebido del PC (M03 y M12), pero no la pérdida de una escritura.

### 5.4 Contraste del modelo de ciclos con la simulación

`test_e2e_cycle_model` registra en cada ciclo el estado de la FSM, el PC y la instrucción, divide la traza en instrucciones (cada entrada a `FETCH` abre una) y compara con el modelo de la sección 3.3 por clase de instrucción y por etapa, con `N` = 16, 32 y 64.

| `N` | `n_h` | Prólogo | Etapa A | Etapa B | Etapa C | Cierre | Total |
|---|---|---|---|---|---|---|---|
| 16 | 9 | 47 | 4 864 | 853 | 690 | 10 | 6 464 |
| 32 | 18 | 47 | 4 864 | 1 701 | 1 375 | 10 | 7 997 |
| 64 | 37 | 47 | 4 864 | 3 397 | 2 750 | 10 | 11 068 |

Los ciclos medidos coinciden exactamente con el modelo en las tres ejecuciones. El total de 11 068 ciclos para `N = 64` difiere en uno de los 11 067 de la sección 5.1 porque aquel se mide desde la escritura de `start` hasta la lectura de `done_flag`, y este desde el primer `FETCH` hasta el último ciclo de la instrucción que escribe `STATUS`. Con 2 227 instrucciones ejecutadas en `N = 64`, el CPI promedio es 4,97.

Aplicado a la imagen completa (16 384 píxeles):

| Caso | Ciclos | Tiempo a 50 MHz |
|---|---|---|
| Todos los píxeles por debajo del umbral (`n_h = 0`) | 1 528 643 | 30,57 ms |
| Todos los píxeles sobre el umbral (`n_h = N`) | 1 610 563 | 32,21 ms |

El costo por píxel es de 53 ciclos en la etapa B y de 40 a 45 en la C.

---

## 6. Defectos encontrados durante la integración

| Defecto | Causa | Corrección |
|---|---|---|
| `lw` cargaba un valor incorrecto | En `MEM_WB` el árbitro ya soltó el bus y `dmem_rdata` refleja otra transacción | `dmem_rdata_lat` muestrea el dato en `MEM_READ` |
| `$readmemh` de Verilator no cargaba `firmware.hex` | `objcopy -O verilog` genera direcciones `@ADDR` y varias palabras por línea | `convert_hex.py` produce `firmware_pure.hex`, una palabra por línea |
| `IMG_SIZE` (0x50010) no se decodificaba | La primera versión del enrutador del Sprint 4 cubría 0x50000 a 0x5000F | Se extendió a 0x50000-0x5001F |
| `done` no se detectaba | En el Sprint 3 venía de `custom_logic` | El adaptador `control_regs_rv32i` detecta la escritura del firmware en `STATUS[1]` |
| `bne` decidía con `rs1 + rs2 == 0` | `funct3 = 001` caía en `default` y la ALU sumaba | `F3_BEQ, F3_BNE: alu_op = SUB`; lo cubre el testbench del docente |
| `UNOPTFLAT` en Verilator | `ir_write = i_ready` y `pc_write = d_ready` hacían que `ctrl` dependiera de los `ready` | `control_unit` genera `ir_write` y `pc_write` solo desde el estado; el datapath los combina con el handshake |
| LEDR (0x40000) sin registro | El enrutador lo decodificaba pero `system_top` no guardaba el dato | Registro de `LEDR_WIDTH` bits legible por host y CPU |
| Un segundo `start` no reprocesaba la imagen | El CPU seguía en el bucle final del firmware con `cpu_run = 0` | `start` y `soft_reset` reinician el CPU durante un ciclo (`cpu_rst_q`); `start` se ignora con `busy = 1` |
| El CPU leía IMEM por el bus de datos | El enrutador permitía cualquier lectura | IMEM por el bus de datos sigue RAZ/WI |
| `TIMER_LIMIT` (0x50008) | No está en la Tabla 2 del enunciado | Se retiró `hw_timer`; 0x50008 es RAZ/WI |
| Literales numéricos en el RTL y en el E2E | Bases MMIO, anchos, incremento del PC y máscara de `jalr` como números | Constantes con nombre en `bus_pkg` y `cpu_pkg` |
| Quartus 20.1 rechazaba dos `import` seguidos y `$readmemh` con parámetro `string` | Restricciones de esa versión | Un solo `import` y `$readmemh` dentro de `ifndef ALTERA_RESERVED_QIS` (solo simulación) |

---

## 7. Firmware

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

La etapa A limpia los 256 contadores. La B calcula el histograma y escribe el índice en HEX en cada iteración. La C binariza contra `THRESHOLD` y al final escribe `STATUS = 2` (`done`).

`firmware_sin_hist.s` (21 instrucciones, mismo subconjunto) omite las etapas A y B y escribe el índice en HEX durante la binarización (`architecture.md`, sección 4.1).

---

## 8. Host Python contra el servidor simulado (AC 9)

`run_system.py` se probó contra `mock_jtag_server.py` con `test.jpeg` redimensionada a 128 × 128.

| # | Caso | Resultado | Figuras |
|---|---|---|---|
| H1 | Normal, `TH = 128` | histograma e imagen exactos | 6 y 7 |
| H2 | CPU sin respuesta | `hang` tras 5 s, código 1 | 8 |
| H3 | `TH = 0` y `TH = 255` | aprobado en ambos | 9 y 10 |
| H4 | Firmware con formato `@` | rechazado antes de conectar | 11 |

El caso H5 del plan de pruebas (`consola.py`) no tiene captura; el uso de la consola en placa se reporta en la sección 9.5.

![Salida de consola del caso H1](assets/host/casonormal.png)

*Figura 6. Caso H1: salida de consola de `run_system.py` con `TH = 128`, que termina en `PASS`.*

![Gráfica del caso H1](assets/host/resultado_mock.png)

*Figura 7. Caso H1: imagen de entrada, imagen binarizada e histograma con la línea del umbral.*

![Caso H2: CPU sin respuesta](assets/host/casohang.png)

*Figura 8. Caso H2: con `--max-wait 5` el CPU no termina y el script informa `hang` a los 5 s. La captura muestra una redacción anterior del mensaje final.*

![Caso H3 con TH = 0](assets/host/casoth0_mock.png)

*Figura 9. Caso H3 con `TH = 0`: la salida binarizada es completamente blanca.*

![Caso H3 con TH = 255](assets/host/casoth255_mock.png)

*Figura 10. Caso H3 con `TH = 255`: la salida binarizada es negra con un único píxel blanco.*

![Caso H4: firmware con formato @](assets/host/casofirmware.png)

*Figura 11. Caso H4: `run_system.py` rechaza `firmware.hex` (formato con direcciones `@`) antes de conectarse al servidor. La captura es de una versión anterior del script, que mostraba la traza de la excepción; la versión actual informa el mismo error como error de argumentos.*

Con `TH = 255` la salida es negra excepto un píxel blanco, que corresponde al bin 255 del histograma; con una comparación `>` ese píxel sería negro, así que el resultado es consistente con `>=`, como exige el enunciado. En H1 la línea del umbral sobre el histograma separa exactamente las regiones negras y blancas de la imagen binarizada. `--max-wait` evita que el script espere indefinidamente cuando el CPU no termina; en la ejecución siguiente, `ensure_idle` aplica `CTRL[1] = soft_reset` si `STATUS.busy = 1`.

---

## 9. Síntesis y temporización

Los reportes de `sprint4/output_files/` corresponden a la compilación completa del sistema integrado con Quartus Prime Lite 25.1 (build 1129), dispositivo `5CSXFC6D6F31C6` (Cyclone V SoC de la DE10-Standard). El flujo terminó con estado `Successful` y la restricción de reloj es `CLOCK_50` a 20 ns (`top_level.sdc`). Los reportes se generaron sin la instancia de SignalTap de la sección 9.4, que agrega lógica y memoria de captura ajenas al diseño. El `.qsf` versionado tiene SignalTap activo (`ENABLE_SIGNALTAP`); para reproducir estas cifras hay que desactivarlo. Incluyen la selección de HEX con `SW[1]` (`hex_view`) y los adaptadores del paso a paso (`cpu_step_adapter`).

### 9.1 Recursos

| Recurso | Uso | Disponible | Porcentaje |
|---|---|---|---|
| ALMs | 1 847 | 41 910 | 4 % |
| Registros | 2 038 | n. a. | n. a. |
| Bits de memoria de bloque | 1 122 304 | 5 662 720 | 20 % |
| Bloques M10K | 136 | 553 | 25 % |
| Bloques DSP | 1 | 112 | <1 % |
| PLL | 0 | 15 | 0 % |
| Pines | 67 | 499 | 13 % |

- **Memoria.** Los 1 122 304 bits son exactamente la suma de las cuatro memorias: IMEM (2 048 × 32 = 65 536), IMG_IN y IMG_OUT (16 384 × 32 = 524 288 cada una) e HIST (256 × 32 = 8 192). Los bits de MLAB son cero: las cuatro se infirieron como M10K.
- **Registros.** El banco de registros aporta 992 bits (31 registros de 32 bits) y el PC, el IR y `dmem_rdata_lat` otros 96. Los dos `cpu_step_adapter` suman 66 (el dato retenido y la marca de transacción completada de cada bus). `vjtag_interface` aporta 162 y `vjtag_bus_bridge` 266, en su mayoría registros de 32 bits para datos, direcciones, cruce de dominios y cola. Esos grupos suman 1 582 de los 1 788 registros que reporta la síntesis; el ajuste reporta 2 038.
- **Lógica.** Con 1 847 ALMs el sistema ocupa el 4 % del dispositivo. El reporte de ajuste por entidad atribuye 1 232,2 a `rv32i_cpu` (de ellos 721,9 a `regfile_32` y 279,0 a `alu_rv32i`, que incluye 247,8 de `alu`), 231,7 a `mmio_router`, 92,7 a `hex_display`, 86,6 a `vjtag_bus_bridge` y 51,8 a `bus_arbiter`.
- **DSP y PLL.** El único bloque DSP lo usa `hex_view` para calcular `estado * 10000 + PC`. La ALU no tiene multiplicador (RV32I base no incluye la extensión M). No se usan PLL: todo el sistema funciona con el reloj de 50 MHz de la placa.

### 9.2 Temporización

| Modelo | Fmax `CLOCK_50` | Fmax `altera_reserved_tck` | Setup `CLOCK_50` | Hold `CLOCK_50` |
|---|---|---|---|---|
| Lento, 1100 mV, 85 C | 58,80 MHz | 66,43 MHz | +2,994 ns | +0,374 ns |
| Lento, 1100 mV, 0 C | 59,76 MHz | 68,08 MHz | +3,267 ns | +0,389 ns |

- **Peor caso de `CLOCK_50` entre los cuatro modelos:** setup +2,994 ns, hold +0,171 ns (modelo rápido), recovery +11,863 ns, removal +0,302 ns y ancho mínimo de pulso +8,427 ns. Ninguna holgura de `CLOCK_50` ni de `altera_reserved_tck` es negativa.
- **Margen sobre 50 MHz.** Con un periodo de 20 ns y una holgura de 2,994 ns, el camino más largo del dominio `CLOCK_50` mide unos 17,0 ns, equivalente a 58,8 MHz (18 % sobre la frecuencia de trabajo).
- **Reloj del JTAG.** Quartus crea `altera_reserved_tck` (30 MHz, 33,333 ns). Los cruces entre `altera_reserved_tck` y `CLOCK_50` se declararon asíncronos en el SDC y se resuelven con los toggles de `vjtag_bus_bridge`, por lo que no se cuentan como caminos temporizados entre relojes.
- **Camino crítico.** Según `report_timing`, va del bit 0 del registro `x2` del banco a la habilitación de escritura de la RAM de imagen de salida, con 17,138 ns de retardo en 12 niveles lógicos. El desglose por tramos y su interpretación están en `evidencia_atributos.md`, sección 2.4.

### 9.3 Ejecución en placa (AC 9)

Se programó la DE10-Standard con el `.sof` compilado el 29 de noviembre, se aplicó reset con `KEY[0]` y se ejecutó `run_system.py` con `test.jpeg` (128 × 128) y `TH = 128`. La salida completa está en `assets/placa/salida_run_system.txt`.

| Paso | Resultado |
|---|---|
| Verificación de CPU inactivo | correcta |
| Carga de firmware | 38 de 38 instrucciones, verificación de muestra correcta |
| Carga de imagen | 16 384 de 16 384 palabras en 5,7 s, verificación de muestra correcta |
| Ejecución | `done` detectado a los 0,09 s |
| Descarga | histograma 256 de 256 y salida 16 384 de 16 384 |
| Validación | `PASS`: histograma e imagen de salida exactos |

![Entrada, salida binarizada e histograma obtenidos en placa](assets/placa/resultado_placa.png)

*Figura 12. Entrada, binarización con `TH = 128` e histograma calculado por el RV32I, obtenidos en la placa. La línea punteada marca el umbral.*

![Displays HEX con 016383 al terminar](assets/placa/prueba_final_imagen.jpg)

*Figura 13. Al terminar, HEX0 a HEX5 muestran `016383` (último índice de píxel, 128 × 128 − 1) y los 10 LEDR están encendidos.*

![Displays HEX en 000000 tras el reset](assets/placa/prueba_reset.jpg)

*Figura 14. Después del reset con `KEY[0]`, los seis displays vuelven a `000000`.*

El valor final `016383` coincide con el último índice de píxel y confirma la conversión a decimal de `hex_display` en hardware. La ejecución del CPU toma de 30,6 a 32,2 ms según la sección 5.4; el host mide 0,09 s porque sondea `STATUS` por JTAG con resolución de décimas de segundo, de modo que esa cifra es una cota superior y no una medición del CPU. La carga de la imagen (5,7 s) la domina el USB-Blaster.

### 9.4 Validación con SignalTap (AC 12)

`sprint4/quartus/top_level.stp` captura a 50 MHz (`CLOCK_50`) `current_state`, `pc_reg`, `ir_reg`, `imem_valid`/`imem_ready`, `dmem_valid`/`dmem_ready`, `cpu_run`, `done_flag`, la salida del paso a paso (`advance`), el pulso del detector de flancos de `KEY[1]`, la petición de fetch que llega al árbitro (`fetch_valid`), la marca de transacción completada del adaptador de fetch (`done_q`) y `vjtag_valid`/`vjtag_ready`. Son 80 señales de un bit con un búfer de 2 048 muestras. Los estados se leen con la codificación de `cpu_pkg` (`0h` FETCH, `1h` DECODE, `2h` MEM_ADR, `3h` MEM_READ, `4h` MEM_WB, `5h` MEM_WRITE, `6h` EXECUTE, `7h` ALU_WB, `8h` BRANCH, `9h` JUMP, `Ah` LUI).

![Captura de SignalTap del arranque](assets/signaltap/captura1_arranque.png)

*Figura 15. Arranque en modo automático: la FSM recorre `0h`, `1h`, `Ah` para tres instrucciones `lui` completas y comienza la cuarta.*

Qué observar:

- `cpu_run` y `advance` están en alto desde la primera muestra.
- En cada `0h`, `imem_valid` dura dos ciclos e `imem_ready` sube en el segundo.
- El `IR` toma `000102B7`, `00020337`, `000303B7` y `00050437`.
- El `PC` avanza de 4 en 4 al salir de `Ah`: cuatro ciclos por `lui`.

![Captura de SignalTap de un acceso a datos](assets/signaltap/captura1_lw.png)

*Figura 16. Acceso a datos: para `lw x9, 0x10(x8)` (`01042483`, `PC = 0x14`) la FSM pasa por `2h`, `3h`, `4h`, y `dmem_valid` y `dmem_ready` se activan en el estado de lectura.*

Qué observar:

- Muestra 0: el `IR` toma `01042483` (`PC = 0x14`).
- Estados `1h`, `2h`, `3h`, `4h` en las muestras 0 a 3.
- Muestra 2 (`3h`): `dmem_valid` y `dmem_ready` en alto.
- Muestra 4: vuelve a `0h` con `PC = 0x18`; la siguiente instrucción (`00C42503`) repite el patrón.

![Captura de SignalTap del fin de ejecución](assets/signaltap/captura2_done.png)

*Figura 17. Fin de ejecución: en `5h` (`sw x16, 4(x8)`, `ir_reg = 01042223`, la escritura de `STATUS.done`) sube `done_flag`, `pc_reg` pasa de `0x90` a `0x94` y `cpu_run` baja un ciclo después.*

Qué observar:

- Muestra -1 (`5h`): `dmem_valid` y `dmem_ready` en alto, la escritura de `STATUS`.
- Muestra 0: sube `done_flag` y el `PC` pasa a `0x94`.
- Muestra 0: `imem_valid` y `fetch_valid` suben sin `imem_ready`.
- Muestra 1: `cpu_run` baja y la petición se retira; la FSM queda en `0h`.

![Captura de SignalTap en modo paso a paso](assets/signaltap/captura3_paso_a_paso.png)

*Figura 18. Con `SW[0] = 1`: secuencia `0h`, `1h`, `Ah` para las instrucciones `lui` del arranque, con `PC` de `0x0` a `0xC`.*

Qué observar:

- `advance` se ve en bajo en las muestras guardadas: el CPU está en paso a paso.
- En los `0h` que empiezan en las muestras 4, 8 y 12, `fetch_valid` aparece primero y después suben `imem_ready` y `done_q`.
- Con la respuesta retenida, `fetch_valid` baja aunque `imem_valid` siga en alto: el adaptador libera el bus.

![Captura de SignalTap de una pulsación de KEY[1]](assets/signaltap/captura3b_pulso.png)

*Figura 19. Con `SW[0] = 1`, una pulsación de `KEY[1]`: la FSM avanza exactamente un estado.*

Qué observar:

- Antes de la pulsación, la FSM está en `0h` con `imem_ready` y `done_q` en alto y `fetch_valid` en bajo: la instrucción está retenida.
- Muestra 0: `pulse_out` y `advance` suben durante exactamente un ciclo.
- Muestra 1: la FSM pasa de `0h` (`FETCH`) a `1h` (`DECODE`) y permanece ahí; el `IR` captura `01042483`.
- El `PC` se mantiene en `0x14`.

![Captura de SignalTap de diez pulsaciones](assets/signaltap/captura3_10_pulsaciones.png)

*Figura 20. Con `SW[0] = 1`, diez cambios de estado consecutivos a lo largo de dos instrucciones `lw`, con `PC` de `0x14` a `0x1C`.*

Qué observar:

- Secuencia `1h`, `2h`, `3h`, `4h`, `0h`, repetida: cinco estados por `lw`.
- El `IR` muestra `01042483` (`lw x9, 0x10(x8)`) y `00C42503` (`lw x10, 0xC(x8)`); al final captura `00249613` (`slli x12, x9, 2`).
- El `PC` cambia al entrar en `0h`: `0x18` y `0x1C`.
- `dmem_valid` y `dmem_ready` se activan en cada `3h`.

![Captura de SignalTap de un acceso del host con el CPU detenido](assets/signaltap/captura4_vjtag.png)

*Figura 21. Con el CPU detenido en `FETCH`, el host completa una transacción por vJTAG.*

Qué observar:

- `advance = 0`, estado `0h`, `PC = 0x20`: el CPU no avanza.
- `done_q`, `imem_valid` e `imem_ready` en alto y `fetch_valid` en bajo: el adaptador retiene la instrucción sin ocupar el bus.
- Muestra 0: `vjtag_valid` y `vjtag_ready` en alto durante un ciclo; el host accede sin pulsaciones.

Las figuras 18 y 20 se capturaron con el calificador de almacenamiento *Transitional*: solo se guardan muestras cuando cambian las señales, de modo que el eje numera muestras y no ciclos de reloj. Las demás muestran ciclos consecutivos de 20 ns.

`done_flag` sube cuando el firmware escribe `STATUS` y `cpu_run` baja un ciclo después, de modo que el CPU se detiene por `done`. En ese ciclo intermedio la figura 17 muestra que el CPU inicia un fetch (`imem_valid = 1`) que se aborta al bajar `cpu_run`, sin recibir `ready`. Las capturas cubren ventanas cortas de una ejecución de unos 1,5 millones de ciclos.

### 9.5 Paso a paso con acceso del host

Prueba del 29 de noviembre de 2026 en la DE10-Standard, con el diseño actual compilado en Quartus Prime Lite 25.1 (setup de `CLOCK_50` en el modelo lento a 85 °C: +3,752 ns, con SignalTap). El host usó `consola.py` y `firmware_sin_hist` sobre `test.jpeg`.

| Paso | Observación |
|---|---|
| `image test.jpeg` en modo automático, `TH = 128` | `done`, imagen de salida exacta |
| `SW[0] = 1`, `TH = 200`, `start`, sin pulsaciones | `STATUS = 1` (`busy`), `IMG_IN[0] = 182`, `IMG_OUT[0] = 255` de la ejecución anterior: el host lee con el CPU detenido |
| `SW[0] = 0` | El CPU termina: `done = 1`, registro HEX = 65532 (desplazamiento del último píxel) |
| `SW[0] = 1`, `TH = 100`, `start` y pulsaciones de `KEY[1]` | `IMG_OUT[0]` pasa de 0 a 255 en la pulsación 61, con los HEX en `050060` (MEM_WRITE, PC 60) |

El número de pulsación coincide con la simulación. Con `firmware.s` la primera lectura de un píxel requiere cerca de 3 900 pulsaciones, porque antes se limpian los 256 contadores, y la primera escritura en `IMG_OUT` cerca de 676 000, porque la etapa C comienza después del histograma.

---

## 10. Limitaciones

- La simulación usa `firmware_pure.hex`, el formato convertido para `$readmemh`.
- `stall_inject` es solo de simulación, afecta `FETCH` y `DATA` y no retiene `valid` hacia el esclavo (sección 5.3).
- El CI no vuelve a correr Questa: audita el resumen local mediante el hash de las fuentes.
- Varios commits del 15 de noviembre comparten la misma marca de tiempo: el trabajo se desarrolló en local y se dividió en commits temáticos que se publicaron en un solo push. El commit `9dd6a37` (2 de noviembre) registró una referencia al directorio de la suite del docente y sus archivos se versionaron en `03df0f9`; antes existían pruebas unitarias por módulo. Los bloques posteriores (`step_clock`, `hex_view`) entraron con sus pruebas en el mismo pull request.
- En paso a paso, completar una imagen exige un número de pulsaciones impracticable: se observan las primeras instrucciones y se vuelve al modo automático para terminar.
- En las capturas con calificador *Transitional* (figuras 18 y 20) el eje no representa tiempo; el pulso de `KEY[1]` se observa en la figura 19.
- La medición en placa de la sección 9.3 fue una sola corrida con una imagen y `TH = 128`; el tiempo de ejecución del CPU no se midió por separado.
- Si el host aborta por `--max-wait`, no distingue píxeles no procesados de píxeles negros, porque la RAM de salida conserva ceros.

---

## 11. Reproducción

```
# Todo (unitarias, docente, E2E, paso a paso y HEX), igual que el CI
make -C sprint4/tests/cocotb

# Solo el testbench del docente sobre las fuentes del equipo
make -C sprint4/tests/cocotb rv32i_prof

# Traza del testbench del docente (genera tests/rv32i_prof/dump.vcd)
make -C sprint4/tests/cocotb rv32i_prof VERILATOR_TRACE=1

# Solo el E2E
make -C sprint4/tests/cocotb e2e

# Validación por mutación (opcional, trabaja sobre una copia)
make -C sprint4/tests/cocotb mutation

# Questa: simulación, resumen y formas de onda (desde sprint4/tests/sv)
vsim -c -do run_questa.do -l transcript.log
python parse_logs.py transcript.log
vsim -view system_top.wlf -do wave_system_top.do
# Capturas con cursores nombrados: wave_marcas_{inicio,stall,lock,done}.do

# Ondas del testbench del docente en Questa (desde sprint4/tests/sv)
vcd2wlf ../rv32i_prof/dump.vcd rv32i_prof.wlf
vsim -view rv32i_prof.wlf -do wave_rv32i_cpu.do
# Captura con cursores nombrados: wave_marcas_instruccion.do
```

Artefactos generados y no versionados: `tests/rv32i_prof/results/dashboard_cpu.html`, `tests/rv32i_prof/results/coverage.json`, `tests/rv32i_prof/dump.vcd`, `tests/cocotb/*/results.xml` y `tests/sv/*.wlf`.

---

## 12. Conclusiones

- El RV32I multiciclo Harvard aprueba los 29 casos del testbench del docente con las fuentes del equipo, sin advertencias de Verilator, y la traza confirma la secuencia de estados prevista para cada clase de instrucción.
- El sistema ejecuta el firmware y produce histograma y binarización exactos, con y sin stalls en ambos buses, y vuelve a ejecutar desde `PC = 0` con cada `start`.
- El modelo de ciclos coincide exactamente con la simulación para `N` = 16, 32 y 64. Para la imagen completa da entre 1,53 y 1,61 millones de ciclos (30,6 a 32,2 ms a 50 MHz).
- Las pruebas detectan los 12 defectos inyectados.
- La síntesis en Quartus 25.1 usa 1 847 ALMs (4 %), 136 bloques M10K (20 % de los bits), un bloque DSP y ningún PLL, y cumple temporización a 50 MHz con holgura de setup de +2,994 ns y Fmax de 58,8 MHz en el peor modelo.
- En la DE10-Standard, `run_system.py` cargó el firmware y la imagen por vJTAG, el CPU llegó a `done`, y el histograma y la imagen binarizada coinciden con la referencia; los displays muestran `016383` al terminar y `000000` tras el reset.
- Las capturas de SignalTap confirman el arranque, un acceso a datos, el fin por `done`, el avance por cada pulsación de `KEY[1]` y un acceso del host con el CPU detenido (sección 9.4). El análisis de atributos (DI y HI) y el camino crítico están en `evidencia_atributos.md`.
- En paso a paso solo se detiene el CPU: en la placa el host leyó MMIO sin pulsaciones y observó la escritura del primer píxel en la pulsación prevista.
