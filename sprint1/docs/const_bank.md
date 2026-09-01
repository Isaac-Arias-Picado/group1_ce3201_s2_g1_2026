# `const_bank.sv` — Documentación de Arquitectura

## 1. Descripción General

Entrega una constante de 8 bits predefinida según la operación activa (`op`), para
usarse como segundo operando (`src_b`) de `u_alu_b` en Modo B. Cada constante fue
diseñada para ejercitar un caso límite específico de su operación correspondiente.


## 2. Tabla de Interfaces

| Señal | Dirección | Ancho | Tipo | Descripción |
|---|---|---|---|---|
| `op` | Entrada | 3 bits | `alu_op_t` | Operación activa, misma señal que reciben ambas ALUs |
| `const_out` | Salida | 8 bits | `logic [7:0]` | Constante correspondiente, se conecta a `src_b` de `u_alu_b` |

## 3. Tabla de Mapeo

| Operación | Constante | Propósito de validación |
|---|---|---|
| `ADD` | `8'hFF` | Suma −1 en complemento a dos; fuerza propagación de acarreo en toda la cadena |
| `SUB` | `8'h01` | Decremento unitario; fuerza préstamo (*borrow*) desde el límite inferior |
| `AND` | `8'hAA` | Máscara alternante (`10101010`); verifica aislamiento de bits pares |
| `OR` | `8'h55` | Máscara alternante inversa (`01010101`); verifica inserción de impares |
| `XOR` | `8'h0F` | Máscara de *nibble* (`00001111`); invierte la mitad inferior del operando |
| `SLL` | `8'h04` | Desplazamiento de 4 posiciones (*nibble shift*); fuerza truncamiento |
| `SRL` | `8'h02` | Desplazamiento de 2 posiciones; verifica inserción de ceros en MSB |
| `SRA` | `8'h03` | Desplazamiento aritmético de 3 posiciones; prueba replicación del bit de signo |

## 4. Decisión de Diseño

Como `alu_op_t` tiene exactamente 8 valores posibles y la tabla cubre los 8, no hay
un caso no contemplado por rango pero igual se declara `unique case` con
`default` explícito:

```sv
import alu_types_pkg::*;

always_comb begin
    unique case (op)
        ADD:     const_out = 8'hFF;
        SUB:     const_out = 8'h01;
        AND:     const_out = 8'hAA;
        OR:      const_out = 8'h55;
        XOR:     const_out = 8'h0F;
        SLL:     const_out = 8'h04;
        SRL:     const_out = 8'h02;
        SRA:     const_out = 8'h03;
        default: const_out = 8'h00;
    endcase
end
```

## 5. Diagrama de Bloques

```mermaid
graph LR
    OP["op: alu_op_t"] --> CB[const_bank]
    CB -->|"const_out 8b"| ALUB["src_b de u_alu_b"]
```
