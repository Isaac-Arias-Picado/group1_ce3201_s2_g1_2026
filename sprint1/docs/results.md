# Resultados de Pruebas Funcionales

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

## 4. Linter (User Story 3.2)

Se corrió `verible-verilog-lint` sobre todos los módulos de `sprint1/src/`, buscando específicamente
evidencia de la regla `case-missing-default`.

Resultado: ningún módulo de la Épica 2 (`ctrl_decoder`, `const_bank`,
`bin_to_bcd`, `seg7_decoder`, `display_mux`, `top_level`) generó advertencias.
Las únicas violaciones encontradas corresponden a `alu.sv`/`alu_types_pkg.sv`, y son exclusivamente de estilo/formato (espacios finales, falta de
newline final, un tab, falta de tipo explícito en parámetro).

Esto corrobora, con una herramienta independiente, lo que ya indicaba
`verilator --lint-only -Wall` durante todo el sprint: ninguna corrida mostró
el warning `LATCH` de Verilator en ningún módulo.

```
alu.sv:3:13-17: Explicitly define a storage type for every parameter and localparam, (WIDTH). [Style: constants] [explicit-parameter-storage-type]
alu.sv:31:1-4: Remove trailing spaces. [Style: trailing-spaces] [no-trailing-spaces]
alu.sv:42:1-4: Remove trailing spaces. [Style: trailing-spaces] [no-trailing-spaces]
alu.sv:43:1: Use spaces, not tabs. [Style: tabs] [no-tabs]
alu.sv:46:1-4: Remove trailing spaces. [Style: trailing-spaces] [no-trailing-spaces]
alu_types_pkg.sv:10:17: Remove trailing spaces. [Style: trailing-spaces] [no-trailing-spaces]
alu_types_pkg.sv:20:27: File must end with a newline. [Style: posix-file-endings] [posix-eof]
```

## 5. Pruebas Negativas, Inyección de Valores Indeterminados (User Story 3.2)

Se diseñó un testbench SystemVerilog puro (`sprint1/tests/sv/tb_x_propagation.sv`),
ejecutado con Icarus Verilog, a diferencia de Verilator, que es un simulador de
solo 2 estados y no modela fielmente la propagación de `x`/`z`, Icarus (y Questa)
son simuladores de 4 estados, necesarios para este tipo de verificación.

### 5.1 Distinción importante: bus de control vs. datos crudos

El AC1 exige específicamente que no se propaguen valores indeterminados desde
el bus de control (`sw_ctrl`), es decir, que un `x`/`z` en el opcode o el
selector de modo no contamine las salidas finales, gracias al `default` de los
`unique case`.

Esto es distinto de inyectar `x`/`z` directamente en un operando
aritmético (`src0_raw`, `src1_raw`): un dato numérico corrupto no puede
"sanearse" por ningún mecanismo de `default`, porque no hay ningún `case`
evaluando un dato, es matemáticamente indefinido (`x + 5` no tiene resultado
posible). Por esta razón, el
testbench separa ambos escenarios: el primero se valida como pass/fail real, el segundo se documenta solo como informativo.

### 5.2 Resultados

**Categoría 1 — Bus de control (5 casos):**

```
Categoria 1: Bus de Control
X Test [todo_x_control]: op es X con sw_ctrl=xxxx (esperado, sin default en el casting)
PASS: [todo_x_control] result_a=0, sin propagacion de X desde el bus de control (sw_ctrl=xxxx)
X Test [opcode_x_parcial]: op es X con sw_ctrl=0xx0 (esperado, sin default en el casting)
PASS: [opcode_x_parcial] result_a=0, sin propagacion de X desde el bus de control (sw_ctrl=0xx0)
PASS: [modo_x] result_a=4, sin propagacion de X desde el bus de control (sw_ctrl=x000)
X Test [control_con_z]: op es X con sw_ctrl=zz01 (esperado, sin default en el casting)
PASS: [control_con_z] result_a=0, sin propagacion de X desde el bus de control (sw_ctrl=zz01)
PASS: [caso_normal_control] result_a=3, sin propagacion de X desde el bus de control (sw_ctrl=0000)
```

Nótese que `op` (la salida directa del casting en `ctrl_decoder`) sí queda en
`X` cuando `sw_ctrl` está corrupto, esto es esperado, ya que el casting no
tiene lógica de saneamiento propia. En los 5 casos
el `default` de la ALU lo contiene correctamente.

**Categoría 2 — Datos crudos (2 casos):**

```
Categoria 2: Datos Crudos
INFO: [operandos_x] corrupcion de datos. result_a=x, operand_8bit=X
INFO: [operandos_z] corrupcion de datos. result_a=x, operand_8bit=Z
```

`operand_8bit` en particular nunca se protege contra corrupción: es una
extensión de signo directa (`assign`) de `src0_raw`/`src1_raw`, sin ningún
`case`/`default` en el camino, arquitectónicamente no existe forma de
"limpiar" un dato numérico sin alterar valores legítimos.

**Resultado global:** `Tests: 5, Errors: 0, ALL_TESTS_PASSED`.

### 5.3 Mecanismo de bloqueo en el Gatekeeper

El target `simulate_icarus` del `Makefile` no se limita a compilar y correr,
verifica explícitamente que la cadena `ALL_TESTS_PASSED` aparezca en la
salida, y retorna código de salida distinto de cero si no la encuentra.

## 6. Cómo Reproducir

Primero hay que encontrarse en la raiz del repositorio y luego se ejecuta lo siguiente:

```bash
cd sprint1/tests/cocotb/alu && make
cd ../ctrl_decoder && make
cd ../const_bank && make
cd ../../../src && verible-verilog-lint *.sv
cd ../tests/sv && make simulate_icarus
```

Los waveforms se generan en cada subcarpeta correspondiente
y pueden inspeccionarse con `gtkwave dump.vcd`.
