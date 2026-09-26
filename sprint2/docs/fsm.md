## 1. FSM de Ensamblaje (`input_fsm`)

Ver también respaldo estático en `docs/img/input_fsm.svg`.

```mermaid
stateDiagram-v2
    [*] --> NIB3: reset (rst_n=0)

    NIB3 --> NIB2: load_pulse=1
    NIB3 --> NIB3: menu != 00 (reinicia ensamblaje)

    NIB2 --> NIB1: load_pulse=1
    NIB2 --> NIB3: menu != 00

    NIB1 --> NIB0: load_pulse=1
    NIB1 --> NIB3: menu != 00

    NIB0 --> DONE: load_pulse=1
    NIB0 --> NIB3: menu != 00

    DONE --> NIB3: menu != 00
    DONE --> DONE: menu == 00 (word_ready=1)
```

*Figura: Diagrama de estados de `input_fsm`. Notar que salir del menú de carga
(`menu != 00`) reinicia el ensamblaje a `NIB3`, sin importar en qué estado
intermedio se encontrara.*

### Tabla de Transiciones

| Estado Actual | Condición | Próximo Estado | Salidas en este estado |
|---|---|---|---|
| `NIB3` | `menu==00` y `load_pulse=1` | `NIB2` | `capture_en=1` (captura `nibble_in` en bits `[15:12]`), `nibble_count=0` |
| `NIB3` | `menu==00` y `load_pulse=0` | `NIB3` | `nibble_count=0` |
| `NIB3` | `menu!=00` | `NIB3` | — |
| `NIB2` | `menu==00` y `load_pulse=1` | `NIB1` | `capture_en=1` (bits `[11:8]`), `nibble_count=1` |
| `NIB2` | `menu==00` y `load_pulse=0` | `NIB2` | `nibble_count=1` |
| `NIB2` | `menu!=00` | `NIB3` | — |
| `NIB1` | `menu==00` y `load_pulse=1` | `NIB0` | `capture_en=1` (bits `[7:4]`), `nibble_count=2` |
| `NIB1` | `menu==00` y `load_pulse=0` | `NIB1` | `nibble_count=2` |
| `NIB1` | `menu!=00` | `NIB3` | — |
| `NIB0` | `menu==00` y `load_pulse=1` | `DONE` | `capture_en=1` (bits `[3:0]`), `nibble_count=3` |
| `NIB0` | `menu==00` y `load_pulse=0` | `NIB0` | `nibble_count=3` |
| `NIB0` | `menu!=00` | `NIB3` | — |
| `DONE` | `menu==00` | `DONE` | `word_ready=1`, `nibble_count=3` |
| `DONE` | `menu!=00` | `NIB3` | — |

## 2. FSM de Ejecución (`exec_fsm`)

Ver también respaldo estático en `docs/img/exec_fsm.svg`.

```mermaid
stateDiagram-v2
    [*] --> IDLE: reset (rst_n=0)

    IDLE --> COMPUTE: advance=1
    IDLE --> IDLE: menu != 11

    COMPUTE --> WRITE: advance=1
    COMPUTE --> IDLE: menu != 11

    WRITE --> DONE: advance=1
    WRITE --> IDLE: menu != 11

    DONE --> COMPUTE: advance=1
    DONE --> IDLE: menu != 11
```

*Figura: Diagrama de estados de `exec_fsm`. `advance` vale `step_pulse` en modo
paso a paso (`step_mode=1`), o `1` fijo en modo automático (`step_mode=0`), en
automático, la FSM avanza un estado por cada ciclo de `CLOCK_50` sin ninguna
pausa, cicla `COMPUTE→WRITE→DONE` continuamente mientras el menú permanezca
en `11`.*

### Tabla de Transiciones

| Estado Actual | Condición | Próximo Estado | Salidas en este estado |
|---|---|---|---|
| `IDLE` | `menu==11` y `advance=1` | `COMPUTE` | `write_enable=0`, `state_code=00` |
| `IDLE` | `menu==11` y `advance=0` (solo posible en paso a paso, sin `step_pulse`) | `IDLE` | `write_enable=0`, `state_code=00` |
| `IDLE` | `menu!=11` | `IDLE` | `write_enable=0`, `state_code=00` |
| `COMPUTE` | `menu==11` y `advance=1` | `WRITE` | `write_enable=0`, `state_code=01` |
| `COMPUTE` | `menu==11` y `advance=0` | `COMPUTE` | `write_enable=0`, `state_code=01` |
| `COMPUTE` | `menu!=11` | `IDLE` | `state_code=01` (antes de forzar `IDLE` en el próximo ciclo) |
| `WRITE` | `menu==11` y `advance=1` | `DONE` | `write_enable=1`, `state_code=10` |
| `WRITE` | `menu==11` y `advance=0` | `WRITE` | `write_enable=1`, `state_code=10` |
| `WRITE` | `menu!=11` | `IDLE` | `state_code=10` |
| `DONE` | `menu==11` y `advance=1` | `COMPUTE` | `write_enable=0`, `state_code=11` |
| `DONE` | `menu==11` y `advance=0` | `DONE` | `write_enable=0`, `state_code=11` |
| `DONE` | `menu!=11` | `IDLE` | `state_code=11` |

### Nota sobre la semántica de `advance`

`advance = step_mode ? step_pulse : 1'b1`. En modo automático, esto satura la
condición de avance a verdadero permanentemente, la FSM nunca se detiene en
un estado, ciclando a la máxima velocidad del reloj. El único punto donde el
usuario puede observar visualmente el estado intermedio de forma confiable es
en modo paso a paso, donde `advance` depende de un pulso discreto generado por
`KEY[1]`.

Importante: `menu` en esta FSM (al igual que en `input_fsm`) recibe la versión
ya sincronizada `menu_sync`, no `SW[7:6]` directamente, ver sección 3 de
`architecture.md` para el detalle de por qué esta sincronización es necesaria.