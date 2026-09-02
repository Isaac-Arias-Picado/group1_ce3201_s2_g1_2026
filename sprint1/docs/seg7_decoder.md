# `seg7_decoder.sv` — Documentación de Arquitectura

## 1. Descripción General

Convierte un dígito decimal (BCD, 0...9) a su patrón de segmentos correspondiente
para un display de 7 segmentos físico. Incluye una entrada de apagado (`blank`)
para forzar el display completo a apagado, usada por `display_mux` en los
displays que no muestran datos en un estado dado.

Se instancia 6 veces (una por display físico) mediante un bloque `generate`, ya que es lógica
estructural repetitiva dependiente de la cantidad de displays disponibles.

## 2. Tabla de Interfaces

| Señal | Dirección | Ancho | Tipo | Descripción |
|---|---|---|---|---|
| `bcd_digit` | Entrada | 4 bits | `logic [3:0]` | Dígito decimal (0...9 válidos; 10...15 tratados como apagado, ver sección 4) |
| `blank` | Entrada | 1 bit | `logic` | `1'b1` fuerza el display completo apagado, sin importar `bcd_digit` |
| `seg_out` | Salida | 7 bits | `logic [6:0]` | Patrón de segmentos, orden `{g,f,e,d,c,b,a}`. |

## 3. Tabla de Mapeo Dígito -> Segmentos

Convención *active-low*, orden de bits `seg_out = {g,f,e,d,c,b,a}`:

| Dígito | `seg_out` (binario) | Hex |
|---|---|---|
| 0 | `1000000` | `0x40` |
| 1 | `1111001` | `0x79` |
| 2 | `0100100` | `0x24` |
| 3 | `0110000` | `0x30` |
| 4 | `0011001` | `0x19` |
| 5 | `0010010` | `0x12` |
| 6 | `0000010` | `0x02` |
| 7 | `1111000` | `0x78` |
| 8 | `0000000` | `0x00` |
| 9 | `0010000` | `0x10` |
| apagado | `1111111` | `0x7F` |


## 4. Safe Branching

Los valores `4'd10` a `4'd15` no representan ningún dígito decimal válido, nunca
deberían llegar en operación normal (los módulos `bin_to_bcd` solo producen 0...9),
pero se cubren explícitamente con `default` para evitar inferencia de *latches*:

```sv
always_comb begin
    if (blank) begin
        seg_out = 7'b1111111;
    end else begin
        unique case (bcd_digit)
            4'd0:    seg_out = 7'b1000000;
            4'd1:    seg_out = 7'b1111001;
            4'd2:    seg_out = 7'b0100100;
            4'd3:    seg_out = 7'b0110000;
            4'd4:    seg_out = 7'b0011001;
            4'd5:    seg_out = 7'b0010010;
            4'd6:    seg_out = 7'b0000010;
            4'd7:    seg_out = 7'b1111000;
            4'd8:    seg_out = 7'b0000000;
            4'd9:    seg_out = 7'b0010000;
            default: seg_out = 7'b1111111; // 10-15 o valores indefinidos -> apagado
        endcase
    end
end
```

## 5. Instanciación mediante `generate`

Los 6 displays físicos (`HEX[5:0]`) se generan con un bucle `generate`, tomando
como entrada un arreglo de 6 dígitos BCD y 6 señales de blanking ya resueltas
por `display_mux`:

```sv
genvar i;
generate
    for (i = 0; i < 6; i++) begin : gen_seg7
        seg7_decoder u_seg7 (
            .bcd_digit (digit_array[i]),
            .blank     (blank_array[i]),
            .seg_out   (hex_out[i])
        );
    end
endgenerate
```

## 6. Diagrama de Bloques

```mermaid
graph LR
    BCD["bcd_digit[3:0]"] --> S7[seg7_decoder]
    BLANK[blank] --> S7
    S7 -->|"seg_out[6:0]"| HEXN[HEX_N físico]
```

## 7. Nota de Integración

`display_mux` pasa a ser responsable de armar `digit_array[5:0]` y
`blank_array[5:0]` según el modo, y de instanciar los 6 `seg7_decoder` vía `generate` para
producir el `hex_out` final de 42 bits.
