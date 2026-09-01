# `bin_to_bcd.sv` — Documentación de Arquitectura

## 1. Descripción General

Convierte un valor binario sin signo a su representación en dígitos
decimales individuales (BCD  *Binary Coded Decimal*, un nibble de 4 bits por
dígito, valores 0–9). Se usa para mostrar operandos y resultados en base 10 en
los displays de 7 segmentos.

Opera exclusivamente sobre magnitud, el signo se
comunica por separado a través de `LEDR`.
Puramente combinacional, mediante el algoritmo **Double Dabble** (*shift-add-3*),
implementado como un bucle desenrollado dentro de un bloque `always_comb`.

## 2. Tabla de Interfaces

| Señal | Dirección | Ancho | Tipo | Descripción |
|---|---|---|---|---|
| `bin_in` | Entrada | `WIDTH` bits | `logic [WIDTH-1:0]` | Valor binario sin signo a convertir |
| `bcd_out` | Salida | `NUM_DIGITS*4` bits | `logic [NUM_DIGITS-1:0][3:0]` | Dígitos decimales, `bcd_out[0]`=unidades, `bcd_out[1]`=decenas, ... |

### Parámetros

| Parámetro | Default | Descripción |
|---|---|---|
| `WIDTH` | 8 | Ancho del valor binario de entrada |
| `NUM_DIGITS` | 3 | Cantidad de dígitos decimales de salida (debe cubrir hasta `2^WIDTH - 1`) |

### Instancias necesarias en el sistema

| Instancia | `WIDTH` | `NUM_DIGITS` | Uso |
|---|---|---|---|
| `u_bcd_modo_a` | 3 | 1 | Magnitud máxima 4 (rango [-4,3])  un solo dígito decimal alcanza, ya coincide con hex, pero se instancia igual por consistencia de interfaz |
| `u_bcd_operand` | 8 | 3 | Conversión de `operand_8bit`/`const_out` en Modo B (magnitud máx. 128) |
| `u_bcd_result` | 8 | 3 | Conversión de `result_b` en Modo B |

## 3. Algoritmo (Double Dabble / Shift-Add-3)

Se desplaza `bin_in` bit a bit hacia un registro de dígitos BCD acumulado. Antes
de cada desplazamiento, cualquier dígito BCD acumulado que sea ≥ 5 se incrementa
en 3, este ajuste evita que un dígito decimal "desborde" más allá de 9 al seguir
desplazando bits. Al terminar de desplazar todos los bits de entrada, el
acumulado contiene los dígitos decimales correctos.

```sv
function automatic logic [NUM_DIGITS-1:0][3:0] bin_to_bcd_f(
    input logic [WIDTH-1:0] bin_in
);
    logic [NUM_DIGITS-1:0][3:0] bcd;
    bcd = '0;
    for (int i = WIDTH-1; i >= 0; i--) begin
        for (int d = 0; d < NUM_DIGITS; d++) begin
            if (bcd[d] >= 5) begin
                bcd[d] = bcd[d] + 4'd3;
            end
        end
        bcd = bcd << 1;
        bcd[0][0] = bin_in[i];
    end
    return bcd;
endfunction

assign bcd_out = bin_to_bcd_f(bin_in);
```



## 4. Diagrama de Bloques

```mermaid
graph LR
    BIN["bin_in WIDTH bits"] --> BCD[bin_to_bcd]
    BCD -->|"bcd_out[0] unidades"| D0[Display N]
    BCD -->|"bcd_out[1] decenas"| D1[Display N+1]
    BCD -->|"bcd_out[2] centenas"| D2[Display N+2]
```
