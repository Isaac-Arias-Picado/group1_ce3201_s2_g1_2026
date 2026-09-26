# Architecture — Sprint 2

## 1. Vista General del Sistema

Convención usada en todos los diagramas de este documento: cada **caja es un
módulo** (instancia de hardware real); cada **flecha es una señal**, rotulada
como `nombre_señal[ancho_en_bits]`. Ningún diagrama de bloques de este
documento contiene condiciones, decisiones ni bifurcaciones — eso corresponde
a los diagramas de estado de `fsm.md`, no a un diagrama de bloques.

```mermaid
graph LR
    RSTB["reset_bridge"]
    SYNC["Sincronizadores y<br/>Detectores de Flanco"]
    CTRL["Captura de Control<br/>(rd/rs1/rs2/opcode)"]
    IFSM["input_fsm"]
    EFSM["exec_fsm"]
    WMUX["Mux de Escritura"]
    REGS["register_bank"]
    ALU["alu"]
    DISP["Cadena de Visualizacion"]
    LEDASSIGN["Ensamblaje de LEDR"]

    KEY0["KEY[0][1]"] --> SYNC0["sync_double_flop<br/>(KEY0)"]
    SYNC0 -->|"sync_key0[1]"| RSTB
    KEY0["KEY[0][1]"] --> RSTB
    CLK["CLOCK_50[1]"] --> RSTB
    CLK --> SYNC
    RSTB -->|"rst_n[1]"| SYNC
    RSTB -->|"rst_n[1]"| CTRL
    RSTB -->|"rst_n[1]"| IFSM
    RSTB -->|"rst_n[1]"| EFSM
    RSTB -->|"rst_n[1]"| REGS
    RSTB -->|"rst_n[1]"| DISP

    SW76["SW[7:6][2]"] --> SYNC
    KEY123["KEY[3:1][3]"] --> SYNC
    SW50["SW[5:0][6]"] --> CTRL

    SYNC -->|"menu_sync[2]"| CTRL
    SYNC -->|"menu_sync[2]"| IFSM
    SYNC -->|"menu_sync[2]"| EFSM
    SYNC -->|"menu_sync[2]"| WMUX
    SYNC -->|"load_pulse[1]"| CTRL
    SYNC -->|"load_pulse[1]"| IFSM
    SYNC -->|"step_pulse[1]"| EFSM
    SYNC -->|"step_mode[1]"| EFSM
    SYNC -->|"step_mode[1]"| LEDASSIGN

    CTRL -->|"rd[2]"| REGS
    CTRL -->|"rs1[2]"| REGS
    CTRL -->|"rs2[2]"| REGS
    CTRL -->|"opcode[3]"| ALU

    IFSM -->|"assembled_word[16]"| WMUX
    IFSM -->|"word_ready[1]"| WMUX
    IFSM -->|"nibble_count[2]"| LEDASSIGN

    EFSM -->|"exec_write_enable[1]"| WMUX
    EFSM -->|"exec_write_enable[1]"| DISP
    EFSM -->|"state_code[2]"| LEDASSIGN

    WMUX -->|"write_enable[1]"| REGS
    WMUX -->|"write_data[16]"| REGS

    REGS -->|"read_data1[16]"| ALU
    REGS -->|"read_data2[16]"| ALU

    ALU -->|"alu_result[16]"| WMUX
    ALU -->|"alu_result[16]"| DISP
    ALU -->|"flags[4]"| LEDASSIGN

    DISP -->|"seg_out[7] x6"| HEX["HEX[5:0]"]
    LEDASSIGN -->|"LEDR[10]"| LEDROUT["LEDR[9:0]"]
```

*Figura 1: Diagrama de bloques del sistema completo, `top_level.sv`.*

Las secciones siguientes detallan, con el mismo formato, los bloques que en
la Figura 1 aparecen agrupados: la ruta de escritura (sección 2), la captura
de control (sección 3), la cadena de visualización (sección 4), y el banco de
registros (sección 5).

## 2. Ruta de Escritura hacia el Banco de Registros

`input_fsm` y `exec_fsm` no se conectan entre sí: ambas alimentan al mismo
`Mux de Escritura`, que es el único bloque que decide qué dato y qué señal de
habilitación llegan a `register_bank`.
Ambas FSMs reciben la misma señal `menu_sync` y cada una solo sale de su
estado de reposo cuando el menú coincide con el suyo (`2'b00` para
Ensamblaje, `2'b11` para Ejecución). Como solo puede haber un menú activo a
la vez, nunca operan simultáneamente. Ambas escriben en el registro indicado
por la última captura de `rd`, sin importar cuál de las dos dispare la escritura.

```mermaid
graph LR
    IFSM["input_fsm"]
    EFSM["exec_fsm"]
    WMUX["Mux de Escritura<br/>(combinacional)"]
    REGS["register_bank"]
    ALU["alu"]

    IFSM -->|"assembled_word[16]"| WMUX
    IFSM -->|"word_ready[1]"| WMUX
    EFSM -->|"exec_write_enable[1]"| WMUX
    ALU -->|"alu_result[16]"| WMUX
    MENU["menu_sync[2]"] --> WMUX

    WMUX -->|"write_enable[1]"| REGS
    WMUX -->|"write_data[16]"| REGS
```

*Figura 2: Bloque `Mux de Escritura`, sus 5 entradas y sus 2 salidas hacia
`register_bank`.*

Internamente (no representado en el diagrama de bloques, es lógica
combinacional dentro del mismo bloque): si `menu_sync == 2'b00`,
`reg_write_enable = word_ready` y `reg_write_data = assembled_word`; si
`menu_sync == 2'b11`, `reg_write_enable = exec_write_enable` y
`reg_write_data = alu_result`; en cualquier otro valor de `menu_sync`,
`reg_write_enable = 0`.

## 3. Captura de Control (rd/rs1/rs2/opcode)

`rd`, `rs1`, `rs2` y `opcode` son señales registradas: se actualizan
únicamente en el flanco de `load_pulse` (derivado de `KEY[2]`), y retienen su
valor al cambiar de menú.

```mermaid
graph LR
    CTRL["Captura de Control<br/>(always_ff)"]
    REGS["register_bank"]
    ALU["alu"]

    SW50["SW[5:0][6]"] --> CTRL
    MENU["menu_sync[2]"] --> CTRL
    LOAD["load_pulse[1]"] --> CTRL
    CLKRST["CLOCK_50[1], rst_n[1]"] --> CTRL

    CTRL -->|"rd[2]"| REGS
    CTRL -->|"rs1[2]"| REGS
    CTRL -->|"rs2[2]"| REGS
    CTRL -->|"opcode[3]"| ALU
```

*Figura 3: Bloque de Captura de Control, entradas y salidas.*

## 4. Cadena de Visualización con Signo

Los displays no reflejan `alu_result` en tiempo real: reflejan
`display_value`, que solo se actualiza cuando `exec_fsm` confirma una
escritura real (`exec_write_enable = 1`).

```mermaid
graph LR
    ALU["alu"]
    EFSM["exec_fsm"]
    DREG["display_value<br/>(always_ff)"]
    SIGNMAG["Signo / Magnitud<br/>(combinacional)"]
    BCD["bin_to_bcd"]
    SEG["seg7_decoder x5"]

    ALU -->|"alu_result[16]"| DREG
    EFSM -->|"exec_write_enable[1]"| DREG

    DREG -->|"display_value[16]"| SIGNMAG

    SIGNMAG -->|"magnitude[16]"| BCD
    SIGNMAG -->|"sign_bit[1]"| HEX5["HEX5[7]"]

    BCD -->|"bcd_digits[20]"| SEG
    SEG -->|"seg_out[7] x5"| HEX04["HEX0-HEX4[7 c/u]"]
```

*Figura 4: Cadena de visualización, desde `alu_result` hasta `HEX[5:0]`.*

`magnitude` se calcula como `-display_value` (negación aritmética completa:
invertir todos los bits y sumar 1), no como `~display_value` (inversión
simple). Usar solo la inversión da un resultado menor en 1 unidad a la
magnitud real (por ejemplo, `-2` invertido da `1` en vez de `2`); fue un
error real detectado en simulación este sprint (ver `results.md`).

## 5. Banco de Registros Discreto de 16 bits

```mermaid
graph LR
    DEC["Decodificador de rd<br/>(combinacional)"]
    X0["Registro x0<br/>(cableado a 0)"]
    X1["Registro x1<br/>(register_16b)"]
    X2["Registro x2<br/>(register_16b)"]
    X3["Registro x3<br/>(register_16b)"]
    MUX1["Mux rs1"]
    MUX2["Mux rs2"]
    WE["write_enable[1]"] --> DEC

    RD["rd[2]"] --> DEC
    DEC -->|"write_en_x1[1]"| X1
    DEC -->|"write_en_x2[1]"| X2
    DEC -->|"write_en_x3[1]"| X3

    WD["write_data[16]"] --> X1
    WD --> X2
    WD --> X3
    CLKRST["clk[1], rst_n[1]"] --> X1
    CLKRST --> X2
    CLKRST --> X3

    X0 -->|"x0_out[16]=0"| MUX1
    X1 -->|"x1_out[16]"| MUX1
    X2 -->|"x2_out[16]"| MUX1
    X3 -->|"x3_out[16]"| MUX1
    X0 -->|"x0_out[16]=0"| MUX2
    X1 -->|"x1_out[16]"| MUX2
    X2 -->|"x2_out[16]"| MUX2
    X3 -->|"x3_out[16]"| MUX2

    RS1["rs1[2]"] --> MUX1
    RS2["rs2[2]"] --> MUX2

    MUX1 -->|"read_data1[16]"| OUT1["read_data1[16]"]
    MUX2 -->|"read_data2[16]"| OUT2["read_data2[16]"]
```

*Figura 5: Banco de registros discreto — decodificador, 4 registros
instanciados explícitamente (`x0` fijo a cero, `x1`-`x3` como `register_16b`),
y los dos multiplexores de lectura.*
