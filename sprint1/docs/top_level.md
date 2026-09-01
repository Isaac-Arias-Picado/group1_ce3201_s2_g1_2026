# `top_level.sv` — Documentación de Arquitectura

## 1. Descripción General

Módulo top-level del sistema. Integra el datapath (ALU A de 3 bits, ALU B de 8 bits),
el banco de constantes, la lógica de control/decodificación, y el multiplexor de
visualización, exponiendo únicamente las señales físicas de la placa.

## 2. Tabla de Interfaces

| Señal | Dirección | Ancho | Descripción |
|---|---|---|---|
| `SW` | Entrada | 10 bits | Switches físicos. `SW[2:0]`=src0, `SW[5:3]`=src1, `SW[9:6]`=control (opcode + modo) |
| `KEY` | Entrada | 1 bit (usado `KEY[0]`) | Botón de toggle de visualización, solo relevante en Modo B |
| `HEX` | Salida | 42 bits (6 displays × 7 bits) | Displays de 7 segmentos |
| `LEDR` | Salida | 10 bits | Bit de signo y banderas de estado de la ALU activa |

## 3. Submódulos Instanciados

| Instancia | Módulo | Parámetros | Propósito |
|---|---|---|---|
| `u_ctrl_decoder` | `ctrl_decoder` | — | Decodifica `SW[9:6]` en `op` (`alu_op_t`)/`modo`; prepara `operand_8bit` con extensión de signo |
| `u_alu_a` | `alu` | `WIDTH=3` | ALU de Modo A (puertos: `src_a`, `src_b`, `op` de tipo `alu_op_t`, `result`, `flags` de tipo `flags_t`) |
| `u_alu_b` | `alu` | `WIDTH=8` | ALU de Modo B (mismos puertos que `u_alu_a`, ancho distinto) |
| `u_const_bank` | `const_bank` | — | Entrega constante de 8 bits según `op` (segundo operando `src_b` de Modo B) |
| `u_bcd_modo_a` (×3) | `bin_to_bcd` | `WIDTH=3`, `NUM_DIGITS=1` | Convierte `src_a_modo_a`, `src_b_modo_a`, `result_a` a dígito decimal |
| `u_bcd_operand` | `bin_to_bcd` | `WIDTH=8`, `NUM_DIGITS=3` | Convierte `operand_8bit` a 3 dígitos decimales |
| `u_bcd_const` | `bin_to_bcd` | `WIDTH=8`, `NUM_DIGITS=3` | Convierte `const_out` a 3 dígitos decimales |
| `u_bcd_result` | `bin_to_bcd` | `WIDTH=8`, `NUM_DIGITS=3` | Convierte `result_b` a 3 dígitos decimales |
| `u_display_mux` | `display_mux` | — | Decide qué dígitos BCD van a cada display según `modo` y `KEY[0]`; consume `flags_t` de la ALU activa |
| `gen_seg7[5:0]` | `seg7_decoder` | — | 6 instancias vía `generate`, una por display físico; convierte dígito BCD a segmentos |


## 4. Decisión de Diseño: Extensión de Bits (3+3 -> 8)

`src1` y `src0` son de 3 bits cada uno, pero Modo B opera sobre 8 bits.
Se resuelve mediante extensión de signo (no relleno con ceros), preservando el valor
en complemento a dos:

```sv
import alu_types_pkg::*;

logic [5:0] concat_6bit;
logic [7:0] operand_8bit;

assign concat_6bit  = {src1, src0};
assign operand_8bit = {{2{concat_6bit[5]}}, concat_6bit};
```

Esta lógica vive dentro de `ctrl_decoder`, no en la ALU, ya que es preparación de datos
del datapath externo a la unidad aritmética. El resultado (`operand_8bit`) se conecta
al puerto `src_a` de `u_alu_b`.

## 5. Diagrama de Bloques

```mermaid
graph TD
    SW["SW[9:0]"] --> CTRL[ctrl_decoder]
    CTRL -->|"op: alu_op_t"| ALU_A["alu WIDTH=3"]
    CTRL -->|"op: alu_op_t"| ALU_B["alu WIDTH=8"]
    CTRL -->|"op: alu_op_t"| CONST[const_bank]
    CTRL -->|modo| MUX[display_mux]
    CTRL -->|"src_a/src_b 3b"| ALU_A
    CTRL -->|"src_a: operand_8bit signo-extendido"| ALU_B
    CONST -->|"const_out -> src_b 8b"| ALU_B
    ALU_A -->|"result_a 3b"| BCD_A[bin_to_bcd x3 WIDTH=3]
    CTRL -->|"src_a/src_b modo A"| BCD_A
    ALU_B -->|"result_b 8b"| BCD_R[bin_to_bcd WIDTH=8]
    CTRL -->|operand_8bit| BCD_OP[bin_to_bcd WIDTH=8]
    CONST -->|const_out| BCD_C[bin_to_bcd WIDTH=8]
    BCD_A -->|digitos BCD| MUX
    BCD_R -->|digitos BCD| MUX
    BCD_OP -->|digitos BCD| MUX
    BCD_C -->|digitos BCD| MUX
    ALU_A -->|"flags: flags_t"| MUX
    ALU_B -->|"flags: flags_t"| MUX
    KEY["KEY[0]"] --> MUX
    MUX -->|"digit_array + blank_array"| SEG7["seg7_decoder x6 (generate)"]
    SEG7 -->|"HEX[5:0]"| HEX_OUT[Displays 7-seg]
    ALU_A -->|flags_t| LEDR_OUT["LEDR"]
    ALU_B -->|flags_t| LEDR_OUT
```

## 6. Modos de Operación

- **Modo A:** operandos de 3 bits, visualización estática simultánea de operandos,
  opcode y resultado en los 6 displays.
- **Modo B:** operandos de 8 bits (extensión de signo desde 6 bits de switches),
  segundo operando tomado del banco de constantes, visualización multiplexada en
  el tiempo mediante `KEY[0]` (alterna entre mostrar operandos y resultado).
