# `display_mux.sv` — Documentación de Arquitectura

## 1. Descripción General

Decide qué datos se muestran en los displays de 7 segmentos (`HEX[5:0]`) y en los
LEDs (`LEDR`), según el modo de operación activo y, en Modo B, el estado de `KEY[0]`.

## 2. Tabla de Interfaces

| Señal | Dirección | Ancho | Tipo | Descripción |
|---|---|---|---|---|
| `modo` | Entrada | 1 bit | `logic` | `1'b0`=Modo A, `1'b1`=Modo B  |
| `key0` | Entrada | 1 bit | `logic` | `KEY[0]` física. |
| `op` | Entrada | 3 bits | `alu_op_t` | Operación activa (para mostrarla en Modo A) |
| `bcd_src_a` | Entrada | 4 bits | `logic [3:0]` | Dígito decimal de `src_a_modo_a`, de `u_bcd_modo_a` |
| `bcd_src_b` | Entrada | 4 bits | `logic [3:0]` | Dígito decimal de `src_b_modo_a`, de `u_bcd_modo_a` (segunda instancia) |
| `bcd_result_a` | Entrada | 4 bits | `logic [3:0]` | Dígito decimal de `result_a`, de `u_bcd_modo_a` (tercera instancia) |
| `flags_a` | Entrada | — | `flags_t` | Banderas de `u_alu_a` |
| `bcd_operand` | Entrada | 12 bits | `logic [2:0][3:0]` | 3 dígitos decimales de `operand_8bit`, de `u_bcd_operand` |
| `bcd_const` | Entrada | 12 bits | `logic [2:0][3:0]` | 3 dígitos decimales de `const_out`, de instancia adicional de `bin_to_bcd` |
| `bcd_result_b` | Entrada | 12 bits | `logic [2:0][3:0]` | 3 dígitos decimales de `result_b`, de `u_bcd_result` |
| `flags_b` | Entrada | — | `flags_t` | Banderas de `u_alu_b` |
| `hex_out` | Salida | 42 bits | `logic [5:0][6:0]` | `HEX[5:0]`, 6 displays × 7 segmentos |
| `ledr_out` | Salida | 10 bits | `logic [9:0]` | `LEDR`, bit de signo + banderas de la ALU activa |


## 3. Asignación de Displays

### Modo A: estático (3 valores, cada uno cabe en 1 dígito decimal: rango [-4,3], magnitud máx. 4)

| Display | Contenido |
|---|---|
| `HEX5` | `bcd_src_b` |
| `HEX4` | `bcd_src_a` |
| `HEX3` | `op` (valor del enum como dígito 0–7, no es BCD, es el código de operación) |
| `HEX2` | apagado |
| `HEX1` | apagado |
| `HEX0` | `bcd_result_a` |

### Modo B, `key0` = estado "operandos", 2 valores de 8 bits, 3 dígitos decimales c/u = 6 dígitos (ocupa los 6 displays completos)

| Display | Contenido |
|---|---|
| `HEX5` | `bcd_operand[2]` (centenas) |
| `HEX4` | `bcd_operand[1]` (decenas) |
| `HEX3` | `bcd_operand[0]` (unidades) |
| `HEX2` | `bcd_const[2]` (centenas) |
| `HEX1` | `bcd_const[1]` (decenas) |
| `HEX0` | `bcd_const[0]` (unidades) |

### Modo B, `key0` = estado "resultado", 1 valor de 8 bits, 3 dígitos decimales

| Display | Contenido |
|---|---|
| `HEX5` | apagado |
| `HEX4` | apagado |
| `HEX3` | apagado |
| `HEX2` | `bcd_result_b[2]` (centenas) |
| `HEX1` | `bcd_result_b[1]` (decenas) |
| `HEX0` | `bcd_result_b[0]` (unidades) |


### `LEDR`

| Bit(s) | Contenido |
|---|---|
| `LEDR[3:0]` | `{Overflow, Carry, Negative, Zero}` de la ALU activa según `modo` |
| `LEDR[4]` | Bit de signo del resultado activo (`result_a[2]` en Modo A, `result_b[7]` en Modo B) |
| `LEDR[9:5]` | Sin uso, forzados a `0` |

## 4. Decisión de Diseño: `KEY[0]`

Como no se dispone de reloj, no se puede crear un comportamiento de *toggle* real
ya que requeriría un elemento de
memoria secuencial, incompatible con la restricción de diseño puramente
combinacional. Se opta por una selección directa por nivel: mientras `key0` esté en
su estado de "presionado", se muestra la escena de resultado; en reposo, se muestra
la escena de operandos.

## 5. Safe Branching

```sv
import alu_types_pkg::*;

always_comb begin
    unique case (modo)
        1'b0: begin // Modo A
            // asignaciones estáticas de HEX según tabla 3.1
        end
        1'b1: begin // Modo B
            unique case (key0)
                1'b0:    ; // estado operandos, ver tabla 3.2
                1'b1:    ; // estado resultado, ver tabla 3.3
                default: ; // apagar displays
            endcase
        end
        default: ; // apagar displays
    endcase
end
```

## 6. Diagrama de Bloques

```mermaid
graph TD
    MODO[modo] --> DM[display_mux]
    KEY0["KEY[0]"] --> DM
    OP["op"] --> DM
    SRC_A_MA[src_a_modo_a] --> DM
    SRC_B_MA[src_b_modo_a] --> DM
    RESULT_A[result_a] --> DM
    FLAGS_A[flags_a] --> DM
    OPERAND8[operand_8bit] --> DM
    CONSTOUT[const_out] --> DM
    RESULT_B[result_b] --> DM
    FLAGS_B[flags_b] --> DM
    DM -->|"HEX[5:0]"| HEXOUT[Displays 7-seg]
    DM -->|LEDR| LEDROUT[LEDs rojos]
```
