# Architecture — Sprint 2

## 1. Vista General del Sistema

El sistema integra el datapath secuencial de 16 bits con la arquitectura
de doble FSM de control, coordinados a través de `top_level.sv`. La
Figura 1 muestra los bloques principales y cómo se conectan entre sí.

```mermaid
graph LR
    KEYS["Sincronizadores y<br/>Detectores de Flanco<br/>(KEY0-KEY3)"] --> AFSM[input_fsm]
    KEYS --> BFSM[exec_fsm]
    KEYS --> CAP["Captura de<br/>rd / rs1 / rs2 / opcode"]

    SW["SW[7:6]<br/>(menu_sync)"] --> AFSM
    SW --> BFSM
    SW --> CAP

    AFSM --> MUX["Mux de<br/>Escritura"]
    BFSM --> MUX
    CAP --> REGS["Banco de<br/>Registros (x0-x3)"]
    MUX --> REGS

    REGS --> ALU["ALU 16-bit<br/>(Sprint 1)"]
    ALU --> DVAL["display_value<br/>(registrado en WRITE)"]
    DVAL --> DISP["Cadena de<br/>Visualizacion<br/>(signo + BCD + 7-seg)"]
    ALU --> LEDS["LEDR: Flags,<br/>Estado FSMs"]

    DISP --> HEX["HEX0-HEX5"]
```

*Figura 1: Vista general del sistema, `top_level.sv`.*

Las secciones siguientes profundizan en las relaciones marcadas en gris: la
interacción entre las dos FSMs (sección 2), la captura registrada de control
(sección 3), y la cadena de visualización con signo (sección 4).

## 2. Interacción entre FSM de Ensamblaje y FSM de Ejecución

`input_fsm` (Ensamblaje) y `exec_fsm` (Ejecución) son máquinas de estado
independientes entre sí, no se comunican directamente, ni una espera a la
otra. Ambas comparten la misma señal `menu_sync`, y cada una solo está "activa"
(fuera de su estado de reposo) cuando ese valor coincide con su menú
correspondiente (`2'b00` para Ensamblaje, `2'b11` para Ejecución). Como el
usuario solo puede tener un menú seleccionado a la vez, nunca están activas
simultáneamente en la práctica.

Ambas convergen en un único punto de contacto: el mux de escritura hacia el
banco de registros, que decide cuál de las dos rutas de escritura está
habilitada según el menú activo.

```mermaid
graph TB
    subgraph "input_fsm (menu = 00)"
        IFSM["Estados:<br/>NIB3 -> NIB2 -> NIB1 -> NIB0 -> DONE"]
        IFSM --> WR["word_ready"]
        IFSM --> AW["assembled_word (16-bit)"]
    end

    subgraph "exec_fsm (menu = 11)"
        EFSM["Estados:<br/>IDLE -> COMPUTE -> WRITE -> DONE -> (repite)"]
        EFSM --> EWR["exec_write_enable"]
    end

    subgraph "Mux de Escritura (combinacional, segun menu_sync)"
        MENU{"menu_sync"}
        MENU -->|"== 00"| PATH_A["write_enable = word_ready<br/>write_data = assembled_word"]
        MENU -->|"== 11"| PATH_B["write_enable = exec_write_enable<br/>write_data = alu_result"]
        MENU -->|"otro"| PATH_C["write_enable = 0"]
    end

    WR --> MENU
    AW --> PATH_A
    EWR --> MENU
    PATH_A --> REGS[Banco de Registros]
    PATH_B --> REGS
    PATH_C --> REGS
```

*Figura 2: Las dos rutas de escritura posibles hacia el banco de registros, mutuamente
excluyentes según el menú activo.*

### Las dos rutas de escritura

- **Ruta de carga inmediata** (`input_fsm`, menú `2'b00`): al completar los 4
  nibbles, `word_ready` se activa por un ciclo, escribiendo directamente
  `assembled_word` en el registro `rd` ya configurado. No involucra a la ALU.
- **Ruta de ejecución** (`exec_fsm`, menú `2'b11`): al alcanzar el estado
  `WRITE`, escribe `alu_result` (la salida combinacional de la ALU, calculada
  a partir de `rs1`/`rs2`/`opcode` ya configurados) en el registro `rd`.

Ambas rutas reutilizan la misma señal física `rd`, es decir, a dónde se
escribe siempre lo decide la última captura de `rd` en el menú de Selección
de Registros, sin importar cuál de las dos FSMs sea la que dispara la
escritura.

## 3. Captura y Persistencia de Control (rd/rs1/rs2/opcode)

`rd`, `rs1`, `rs2` y `opcode` son señales registradas, no
combinacionales, osea, estas se actualizan únicamente en el flanco de `KEY[2]` (Load),
y retienen su valor al cambiar de menú. Esto habilita un protocolo de
configuración en varios pasos (por ejemplo: seleccionar registros en el menú
`2'b01`, después seleccionar el opcode en el menú `2'b10`, sin perder la
selección de registros ya hecha).

```mermaid
graph LR
    SW["SW[5:0]"] --> CAP{"Captura<br/>(always_ff,<br/>en flanco de KEY2)"}
    MENU["menu_sync"] --> CAP
    LOAD["pulse_key2"] --> CAP

    CAP -->|"menu_sync == 01"| SET_REGS["rd  <= SW[5:4]<br/>rs1 <= SW[3:2]<br/>rs2 <= SW[1:0]"]
    CAP -->|"menu_sync == 10"| SET_OP["opcode <= decode(SW[2:0])"]
    CAP -->|"otro menu"| HOLD["(retiene valor previo,<br/>sin nueva asignacion)"]

    SET_REGS --> REG_OUT["rd, rs1, rs2<br/>(persisten)"]
    SET_OP --> OP_OUT["opcode<br/>(persiste)"]
    HOLD --> REG_OUT
    HOLD --> OP_OUT
```

*Figura 3: La captura solo actualiza el campo correspondiente al menú activo en el
instante del pulso; en cualquier otro menú, el flip-flop retiene su valor anterior
de forma nativa, sin necesitar una asignación explícita.*


## 4. Cadena de Visualización con Signo

Los displays `HEX0`–`HEX5` no reflejan el resultado de la ALU en tiempo real, estos
reflejan `display_value`, un registro que solo se actualiza cuando `exec_fsm`
confirma una escritura real (estado `WRITE`). Esto es especialmente visible en
modo paso a paso: el usuario puede navegar el menú de opcode o configurar
registros sin que los displays adelanten un resultado todavía no confirmado.

```mermaid
graph LR
    ALU_R["alu_result (16-bit,<br/>complemento a 2)"] --> DVAL{"display_value<br/>(always_ff)"}
    EWR["exec_write_enable"] --> DVAL

    DVAL -->|"solo actualiza si<br/>exec_write_enable = 1"| DVAL_OUT["display_value<br/>(congelado hasta<br/>proxima escritura)"]

    DVAL_OUT --> SIGN{"sign_bit =<br/>display_value[15]"}
    DVAL_OUT --> MAG{"magnitude =<br/>sign_bit ? -display_value<br/>: display_value"}

    MAG --> BCD["bin_to_bcd<br/>(5 digitos)"]
    BCD --> D0[seg7_decoder x5] --> HEX04["HEX0-HEX4<br/>(magnitud)"]

    SIGN -->|"1: guion<br/>0: apagado"| HEX5["HEX5<br/>(signo, asignacion directa)"]
```

*Figura 4: `HEX5` no pasa por `seg7_decoder`, se asigna directamente según `sign_bit`,
ya que solo necesita representar dos estados (guion o apagado), no un dígito completo.*

### Por qué la magnitud usa negación aritmética, no inversión de bits

`magnitude` se calcula como `-display_value` (negación aritmética completa,
equivalente a complemento a dos: invertir todos los bits y sumar 1), no como
`~display_value` (inversión simple de bits). Usar solo la inversión produce un
resultado consistentemente menor en 1 unidad a la magnitud real, por ejemplo,
`-2` invertido da `1` en vez de `2`. Este fue un error real detectado durante
las pruebas de simulación de este sprint (ver `results.md`).

## 5. Banco de Registros Discreto de 16 bits

### Diagrama de Bloques

```mermaid
graph TB
    subgraph "Entradas de Control"
        WR_EN[write_enable]
        RD[rd 2-bits]
        RS1[rs1 2-bits]
        RS2[rs2 2-bits]
        WD[write_data 16-bits]
        CLK[clk]
        RST[rst_n]
    end

    subgraph "Decodificador de Escritura"
        DEC[Decodificador]
        DEC --> |rd == 01| EN1[write_en_x1]
        DEC --> |rd == 10| EN2[write_en_x2]
        DEC --> |rd == 11| EN3[write_en_x3]
        DEC --> |rd == 00| EN0[write_en_x0 = 0]
    end

    subgraph "Banco de Registros (Instanciación Explícita)"
        direction LR
        REG_X0[Registro x0<br/>cableado a 0]
        REG_X1[Registro x1<br/>16 bits]
        REG_X2[Registro x2<br/>16 bits]
        REG_X3[Registro x3<br/>16 bits]
        
        EN0 -.->|ignorado| REG_X0
        EN1 -->|write_en| REG_X1
        EN2 -->|write_en| REG_X2
        EN3 -->|write_en| REG_X3
        
        WD --> REG_X1
        WD --> REG_X2
        WD --> REG_X3
    end

    subgraph "Multiplexores de Lectura"
        MUX1[MUX rs1]
        MUX2[MUX rs2]
        
        REG_X0 -->|x0_out| MUX1
        REG_X1 -->|x1_out| MUX1
        REG_X2 -->|x2_out| MUX1
        REG_X3 -->|x3_out| MUX1
        
        REG_X0 -->|x0_out| MUX2
        REG_X1 -->|x1_out| MUX2
        REG_X2 -->|x2_out| MUX2
        REG_X3 -->|x3_out| MUX2
        
        RS1 -->|selección| MUX1
        RS2 -->|selección| MUX2
    end

    subgraph "Salidas"
        RD1[read_data1 16-bits]
        RD2[read_data2 16-bits]
    end

    MUX1 --> RD1
    MUX2 --> RD2
    
    CLK --> REG_X1
    CLK --> REG_X2
    CLK --> REG_X3
    RST --> REG_X1
    RST --> REG_X2
    RST --> REG_X3