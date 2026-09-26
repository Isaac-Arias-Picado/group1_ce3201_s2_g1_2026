# Interface Control Document (ICD) — Sprint 2

## 1. Contrato de Interfaz de `top_level.sv`

### Entradas físicas

| Señal | Ancho | Descripción |
|---|---|---|
| `CLOCK_50` | 1 | Reloj físico de 50 MHz. Dominio único de todo el sistema. |
| `SW[9:8]` | 2 | Reservados para modos auxiliares/depuración (Sin funcion asignada). |
| `SW[7:6]` | 2 | Menú local. Ver sección 3. |
| `SW[5:0]` | 6 | Campos de entrada, su significado depende del menú activo (ver sección 3). |
| `KEY[0]` | 1 | Reset global, activo-bajo. Pasa por `reset_bridge`. |
| `KEY[1]` | 1 | Stepping, activo-bajo, detectado por flanco. Solo tiene efecto si `KEY[3]` está sostenido (modo paso a paso). |
| `KEY[2]` | 1 | Load, activo-bajo, detectado por flanco. Dispara la captura de `rd`/`rs1`/`rs2`/`opcode`, o el avance del ensamblaje de nibbles, según el menú activo. |
| `KEY[3]` | 1 | Selector de modo de ejecución. Sostenido (nivel, no flanco) = paso a paso; en reposo = automático (avanza cada ciclo de `CLOCK_50`). |

### Salidas físicas

| Señal | Ancho | Descripción |
|---|---|---|
| `HEX0`–`HEX4` | 7 c/u | Magnitud del resultado en decimal (BCD -> 7 segmentos), 5 dígitos, sin ceros suprimidos. |
| `HEX5` | 7 | Dedicado al signo. Muestra el patrón de guion (segmento `g` únicamente) si el resultado es negativo; apagado si es positivo o cero. No pasa por el decoder BCD genérico. |
| `LEDR[9]` | 1 | Refleja el estado sincronizado de `KEY[3]` (modo activo: 1=paso a paso, 0=automático). |
| `LEDR[8]` | 1 | Auxiliar, sin función asignada. Fijo en 0. |
| `LEDR[7:4]` | 4 | Banderas de la ALU, en orden `{Negative, Zero, Carry, Overflow}`. Ver nota sobre `Carry` abajo. |
| `LEDR[3:2]` | 2 | Estado codificado de `exec_fsm` (`00`=IDLE, `01`=COMPUTE, `10`=WRITE, `11`=DONE). |
| `LEDR[1:0]` | 2 | Contador de nibbles ya cargados por `input_fsm` (0 a 3). |

### Nota sobre la bandera `Carry` en operaciones de resta

Siguiendo la convención ARM, `Carry=1` en una operación `SUB` indica ausencia de préstamo (`A ≥ B`), no la presencia de acarreo en el sentido intuitivo. Un `SUB` donde el resultado es exactamente cero (`A == B`) enciende `Carry` junto con `Zero`, comportamiento esperado, no un error.

## 2. Especificación del Banco de Registros (`x0`–`x3`)

| Señal | Ancho | Descripción |
|---|---|---|
| `rd` | 2 | Selector de registro destino. `00`=x0, `01`=x1, `10`=x2, `11`=x3. |
| `rs1`, `rs2` | 2 c/u | Selectores de registro fuente, misma codificación que `rd`. |
| `write_enable` | 1 | Pulso síncrono de un ciclo que confirma la escritura en `rd`. |
| `write_data` | 16 | Dato a escribir, válido solo junto con `write_enable`. |
| `read_data1`, `read_data2` | 16 c/u | Lecturas combinacionales de `rs1`/`rs2` respectivamente. |

**Protección de `x0`:** `x0` nunca recibe escritura, independientemente del valor de `write_enable`/`write_data`, la lógica de habilitación individual de cada registro de propósito general excluye explícitamente `rd == 2'b00`. Al leerse (`rs1` o `rs2` apuntando a `x0`), siempre devuelve `16'h0000`.

**Instanciación:** los 4 registros son 4 instancias discretas de `register_16b`, no un arreglo indexado.

## 3. Protocolo de Menú Local

`SW[7:6]` selecciona uno de 4 menús. El valor de `SW[7:6]` se sincroniza internamente (registro `menu_sync`) antes de alimentar cualquier FSM, para absorber glitches mecánicos de transición entre posiciones del switch, el usuario no necesita esperar nada especial al cambiar de menú, la sincronización es transparente.

| `SW[7:6]` | Menú | Campos activos en `SW[5:0]` |
|---|---|---|
| `2'b00` | Carga de nibbles | `SW[3:0]` = nibble a capturar |
| `2'b01` | Selección de registros | `SW[5:4]`=`rd`, `SW[3:2]`=`rs1`, `SW[1:0]`=`rs2` |
| `2'b10` | Selección de opcode | `SW[2:0]` = código de operación (0=ADD .. 7=SRA) |
| `2'b11` | Ejecución | (sin campos adicionales; usa `KEY[1]`/`KEY[3]`) |

### Persistencia entre menús

`rd`, `rs1`, `rs2` y `opcode` son valores registrados (capturados únicamente en el flanco de `KEY[2]`, mientras el menú correspondiente está activo). Cambiar de menú **no** altera estos valores, permanecen fijos hasta la próxima captura explícita. Esto habilita el flujo de configuración en varios pasos sin perder lo ya configurado.

### Protocolo de carga de un operando de 16 bits (menú `2'b00`)

1. (Requisito previo) `rd` ya debe estar configurado con el registro destino, vía el menú `2'b01`.
2. Colocar el nibble más significativo en `SW[3:0]`, pulsar `KEY[2]`.
3. Colocar el siguiente nibble (bits 11:8), pulsar `KEY[2]`.
4. Repetir para bits 7:4 y bits 3:0, 4 pulsos en total, cambiando `SW[3:0]` antes de cada pulso.
5. Al completar el 4º nibble, la palabra ensamblada se escribe automáticamente en el registro `rd` configurado, no requiere pasar por el menú de Ejecución.

`LEDR[1:0]` refleja cuántos nibbles ya se cargaron (0 a 3) como retroalimentación visual durante el proceso.

### Protocolo de ejecución (menú `2'b11`)

Requiere `rd`/`rs1`/`rs2`/`opcode` ya configurados en pasos anteriores.

- **Modo automático** (`KEY[3]` en reposo): `exec_fsm` avanza un estado por cada ciclo de `CLOCK_50`, ciclando continuamente `COMPUTE→WRITE→DONE→COMPUTE→...` mientras el menú permanezca en `2'b11`. A simple vista, el resultado aparece de inmediato.
- **Modo paso a paso** (`KEY[3]` sostenido): cada pulso de `KEY[1]` avanza la FSM un estado. Los displays (`HEX0`–`HEX5`) permanecen congelados con el último resultado confirmado hasta que la FSM efectivamente atraviese el estado `WRITE`, no reflejan un cálculo "en vivo" de la ALU mientras se navega por otros menús o estados intermedios.