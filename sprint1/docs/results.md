# User Story 3.1 — Resultados de Pruebas Funcionales

## 1. Resumen General

Se validaron mediante cocotb (Verilator como backend) los tres módulos: `alu`, `ctrl_decoder`, y `const_bank`.

| Módulo | Tests | Resultado | Cobertura |
|---|---|---|---|
| `alu` | 6 |  6/6 | Overflow (falsos positivos/negativos), retención de signo en SRA |
| `ctrl_decoder` | 3 |  3/3 | Passthrough de operandos, bit de modo, extensión de signo (64 combinaciones) |
| `const_bank` | 1 |  1/1 | Las 8 constantes de la Tabla 2 del backlog |

## 2. Waveforms Representativos

### 2.1 Caso sin overflow (`SUB`, signos iguales) 

`src_a=0xF5 (-11)`, `src_b=0xD4 (-44)` -> `Overflow=0`.

![Waveform SUB sin overflow](./img/waveform_sub_no_overflow.png)

### 2.2 Caso con overflow real (`ADD`, ambos positivos máximos)

`src_a=0x7F (127)`, `src_b=0x7F (127)` -> `Overflow=1`,
`result=0xFE` (valor "envuelto", -2 en complemento a dos), evidenciando el
desbordamiento real del rango de 8 bits con signo.

![Waveform ADD con overflow](./img/waveform_add_overflow.png)

## 3. Detalle de Casos Cubiertos

### `alu` (WIDTH=8)

- Suma de operandos con signos opuestos: 50 casos aleatorios, sin falsos overflow.
- Resta de operandos con signo igual: 50 casos aleatorios, sin falsos overflow.
- Overflow real en ADD (127+127).
- Overflow real en SUB (-128-1).
- Retención de signo en SRA para operando negativo (-8 >> 1 = -4, MSB preservado).
- SRA sin extensión indebida para operando positivo (40 >> 2 = 10).

### `ctrl_decoder`

- Passthrough de `src0_raw`/`src1_raw` hacia `src_a_modo_a`/`src_b_modo_a`.
- Decodificación de `op` desde `sw_ctrl[2:0]`.
- Bit de modo (`sw_ctrl[3]`) para ambos valores posibles.
- Extensión de signo de 6 a 8 bits: las 64 combinaciones  de
  `src0_raw`/`src1_raw` (8x8), comparadas contra un modelo de referencia
 implementado en Python.

### `const_bank`

- Las 8 operaciones (`ADD` a `SRA`) entregan la constante exacta.

## 4. Cómo Reproducir

Primero hay que encontrarse en la raiz del repositorio y luego se ejecuta lo siguiente:

```bash
cd sprint1/tests/cocotb/alu && make
cd ../ctrl_decoder && make
cd ../const_bank && make
```

Los waveforms se generan en cada subcarpeta correspondiente
y pueden inspeccionarse con `gtkwave dump.vcd`.
