# `ctrl_decoder.sv` — Documentación de Arquitectura

## 1. Descripción General

Decodifica los switches de control (`SW[9:6]`) en la operación (`op`, tipo `alu_op_t`)
y el modo de operación (Modo A / Modo B). Adicionalmente, prepara el operando de 8 bits
para Modo B mediante extensión de signo, concatenando `src1`/`src0` (3+3 bits) y
extendiendo a 8 bits.


## 2. Tabla de Interfaces

| Señal | Dirección | Ancho | Tipo | Descripción |
|---|---|---|---|---|
| `sw_ctrl` | Entrada | 4 bits | `logic [3:0]` | `SW[9:6]`. `sw_ctrl[3]`=modo, `sw_ctrl[2:0]`=opcode crudo |
| `src0_raw` | Entrada | 3 bits | `logic [2:0]` | `SW[2:0]`  operando 1 sin procesar |
| `src1_raw` | Entrada | 3 bits | `logic [2:0]` | `SW[5:3]`  operando 2 sin procesar |
| `op` | Salida | 3 bits | `alu_op_t` | Código de operación decodificado, mismo valor para ALU A y ALU B |
| `modo` | Salida | 1 bit | `logic` | `1'b0`=Modo A, `1'b1`=Modo B |
| `src_a_modo_a` | Salida | 3 bits | `logic [2:0]` | Operando 1 para `u_alu_a` (pasa directo desde `src0_raw`) |
| `src_b_modo_a` | Salida | 3 bits | `logic [2:0]` | Operando 2 para `u_alu_a` (pasa directo desde `src1_raw`) |
| `operand_8bit` | Salida | 8 bits | `logic [7:0]` | Operando 1 para `u_alu_b`, con extensión de signo desde 6 a 8 bits |

## 3. Decisiones de Diseño

### 3.1 Mapeo de bits de control

`SW[9:6]` (4 bits) se convierte en:

- `SW[9]` -> selector de modo
- `SW[8:6]` -> mapea directamente a los 3 bits de `alu_op_t` (los 8 valores del enum
  cubren exactamente el espacio de 3 bits, por lo que todo valor posible de
  `SW[8:6]` corresponde a una operación válida, no hay combinaciones no definidas
  en este caso particular, a diferencia de otros campos de control).

### 3.2 Extensión de signo

```sv
import alu_types_pkg::*;

logic [5:0] concat_6bit;

assign concat_6bit  = {src1_raw, src0_raw};
assign operand_8bit = {{2{concat_6bit[5]}}, concat_6bit};
```

### 3.3 Safe branching

Aunque el mapeo de `op` no tiene casos inválidos (los 8 valores de 3 bits cubren
el enum completo), el campo `modo` sí se decodifica con `unique case` y `default`
explícito:

```sv
always_comb begin
    unique case (sw_ctrl[3])
        1'b0:    modo = MODE_A;
        1'b1:    modo = MODE_B;
        default: modo = MODE_A;
    endcase
end
```

## 4. Diagrama de Bloques

```mermaid
graph LR
    SWCTRL["sw_ctrl[3:0]"] --> DEC[ctrl_decoder]
    SRC0["src0_raw[2:0]"] --> DEC
    SRC1["src1_raw[2:0]"] --> DEC
    DEC -->|"op: alu_op_t"| OP_OUT[op]
    DEC -->|modo| MODO_OUT[modo]
    DEC -->|"src_a_modo_a"| SA_OUT[a u_alu_a]
    DEC -->|"src_b_modo_a"| SB_OUT[a u_alu_a]
    DEC -->|"operand_8bit signo-extendido"| OP8_OUT[a u_alu_b]
```
