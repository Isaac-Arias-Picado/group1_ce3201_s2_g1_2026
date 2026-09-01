# Instancias de `alu.sv` — Documentación de Arquitectura

## 1. Descripción General

El sistema instancia el módulo `alu` dos veces, de forma permanente y
en paralelo. Ambas
instancias calculan su resultado de forma continua y simultánea, independientemente
del modo activo. La selección de cuál resultado se propaga hacia las salidas
físicas ocurre exclusivamente en display_mux.


## 2. Tabla de Interfaces

| Señal | Dirección | Ancho | Tipo | Descripción |
|---|---|---|---|---|
| `src_a` | Entrada | `WIDTH` bits | `logic [WIDTH-1:0]` | Operando 1 |
| `src_b` | Entrada | `WIDTH` bits | `logic [WIDTH-1:0]` | Operando 2 |
| `op` | Entrada | 3 bits | `alu_op_t` | Operación a ejecutar |
| `result` | Salida | `WIDTH` bits | `logic [WIDTH-1:0]` | Resultado |
| `flags` | Salida | — | `flags_t` | Banderas de estado (Zero, Negative, Carry, Overflow) |

## 3. Instancias en `top_level.sv`

| Instancia | `WIDTH` | `src_a` conectado a | `src_b` conectado a | Propósito |
|---|---|---|---|---|
| `u_alu_a` | 3 | `src_a_modo_a` (de `ctrl_decoder`) | `src_b_modo_a` (de `ctrl_decoder`) | Modo A: ambos operandos vienen directo de los switches |
| `u_alu_b` | 8 | `operand_8bit` (de `ctrl_decoder`, signo-extendido) | `const_out` (de `const_bank`) | Modo B: primer operando de switches extendido, segundo operando del banco de constantes |

Ambas instancias comparten la misma señal `op` (proveniente de `ctrl_decoder`), ya
que la operación seleccionada aplica igual sin importar el modo, lo que cambia es
el ancho de los operandos y el origen del segundo operando.

## 4. Ejemplo de Instanciación

```sv
import alu_types_pkg::*;

alu #(
    .WIDTH(3)
) u_alu_a (
    .src_a  (src_a_modo_a),
    .src_b  (src_b_modo_a),
    .op     (op),
    .result (result_a),
    .flags  (flags_a)
);

alu #(
    .WIDTH(8)
) u_alu_b (
    .src_a  (operand_8bit),
    .src_b  (const_out),
    .op     (op),
    .result (result_b),
    .flags  (flags_b)
);
```

## 5. Diagrama de Bloques

```mermaid
graph LR
    CTRL[ctrl_decoder] -->|"src_a_modo_a, src_b_modo_a"| ALUA["u_alu_a WIDTH=3"]
    CTRL -->|"op: alu_op_t"| ALUA
    CTRL -->|"op: alu_op_t"| ALUB["u_alu_b WIDTH=8"]
    CTRL -->|operand_8bit| ALUB
    CONST[const_bank] -->|const_out| ALUB
    ALUA -->|"result_a, flags_a"| MUX[display_mux]
    ALUB -->|"result_b, flags_b"| MUX
```
