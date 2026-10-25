# ICD — Interface Control Document

CE 3201 — Taller de Diseño Digital · Sprint 3: procesamiento de imágenes mediante custom logic y comunicación con host PC

---

## 1. Propósito

Especifica el tipo de interfaz, los anchos de bus, el mapa MMIO, los campos de los registros CTRL, STATUS, TIMER_LIMIT y THRESHOLD, y el protocolo vJTAG entre el host PC y la FPGA (AC 10).

---

## 2. Tipo de interfaz

| Interfaz | Tipo | Ancho | Dominio |
|----------|------|-------|---------|
| Host ↔ FPGA | Intel Virtual JTAG (`altera_virtual_jtag`), vía USB-Blaster | 32 bits de dirección, 32 bits de dato | `tck` |
| Puente ↔ bus interno | `valid/ready` | 32 bits de dirección, 32 bits de dato | `CLOCK_50` |
| Bus interno | `valid/ready` (AMBA-AXI style) | 32 bits | `CLOCK_50` |

---

## 3. Protocolo de bus interno (`valid/ready`)

| Señal | Dirección | Ancho | Descripción |
|-------|-----------|-------|-------------|
| `addr` | M → S | 32 | Dirección alineada a palabra |
| `wdata` | M → S | 32 | Dato de escritura |
| `we` | M → S | 1 | 1 = escritura, 0 = lectura |
| `valid` | M → S | 1 | El manager presenta una transacción |
| `ready` | S → M | 1 | El subordinate acepta la transacción |
| `rdata` | S → M | 32 | Dato de lectura |

**Reglas:**

1. **Backpressure (AC 1):** con `ready = 0`, el manager mantiene `addr`, `wdata` y `we` estables.
2. **Transferencia:** ocurre cuando `valid & ready = 1`.
3. **Lecturas:** `rdata` es válido en el ciclo en que `ready = 1`.
4. **Escrituras:** se completan cuando `ready = 1`.

---

## 4. Mapa de memoria MMIO

| Rango (hex) | Destino | Ancho | Descripción |
|-------------|---------|-------|-------------|
| `0x00000–0x0FFFF` | RAM, búfer de entrada | 64 KB | Imagen de 128×128 px, un píxel por palabra de 32 bits |
| `0x10000–0x1FFFF` | RAM, búfer de salida | 64 KB | Imagen binarizada (0 o 255) |
| `0x20000–0x2007C` | Banco de registros x0–x31 | 128 B | 32 registros de 32 bits |
| `0x30000` | LEDR | 10 bits | LEDs rojos de la DE10-Standard |
| `0x30004` | HEX | 24 bits | Seis displays de 7 segmentos |
| `0x40000` | CTRL | 32 bits | Ver §5.1 |
| `0x40004` | STATUS | 32 bits | Ver §5.2 |
| `0x40008` | TIMER_LIMIT | 32 bits | Ver §5.3 |
| `0x4000C` | THRESHOLD | 32 bits | Ver §5.4 |
| `0xFFFFFFF0` | Estado del puente vJTAG | 32 bits | Solo lectura, no llega al bus. Ver §7.4 |
| Otros | — | — | **RAZ** en lectura, **WI** en escritura |

---

## 5. Registros de control

### 5.1 CTRL (0x40000)

| Bit | Nombre | Tipo | Descripción |
|-----|--------|------|-------------|
| 0 | `start` | W1P | Pulso de escritura: arranca la FSM, reinicia el temporizador, limpia los flags sticky y pone x5 en 0 |
| 1 | `soft_reset` | W1P | Reinicio forzado de la FSM y limpieza de flags sticky |
| 31:2 | Reservado | — | Escribir 0 |

Leer CTRL devuelve `0x00000000`.

### 5.2 STATUS (0x40004)

| Bit | Nombre | Tipo | Descripción |
|-----|--------|------|-------------|
| 0 | `busy` | RO | 1 mientras la FSM procesa. Baja con timeout |
| 1 | `done` (sticky) | RO | 1 al procesar 16384 píxeles. Se limpia con `start` o `soft_reset` |
| 2 | `timeout` (sticky) | RO | 1 al alcanzar TIMER_LIMIT. Se limpia con `start` o `soft_reset` |
| 31:3 | Reservado | — | 0 |

### 5.3 TIMER_LIMIT (0x40008)

Valor de 32 bits con el número máximo de ciclos de 50 MHz permitidos. El temporizador cuenta solo mientras `busy = 1`.

### 5.4 THRESHOLD (0x4000C)

Valor de 32 bits con el umbral TH. Binarización: `P ≥ TH → 255`, si no `0`.

---

## 6. Convención de registros del banco

Ver `architecture.md` §3 para la justificación de cada registro.

| Registro | Uso |
|----------|-----|
| x0 | Cero cableado |
| x1 | Dirección base de entrada (0x00000) |
| x2 | Dirección base de salida (0x10000) |
| x3 | Valor del píxel leído |
| x4 | Umbral TH |
| x5 | Contador de píxeles completados: 0 al arrancar, `k` tras escribir `k` píxeles, 16384 al terminar. Tras un timeout, el número de píxeles escritos |
| x6–x31 | Libres |

---

## 7. Protocolo vJTAG

### 7.1 Instrucciones (IR, 2 bits)

| IR | Operación | Descripción |
|----|-----------|-------------|
| 0 | BYPASS | Ruta directa TDI → TDO |
| 1 | WRITE | Escritura MMIO: DR1 lleva el dato y el puente lanza la transacción |
| 2 | READ | Lectura MMIO: el puente lanza la lectura y DR2 recibe el dato |
| 3 | SET_ADDR | Carga DR_ADDR con la dirección destino |

### 7.2 Flujo de escritura

1. `SET_ADDR` con la dirección de 32 bits.
2. `WRITE` con el dato de 32 bits. El toggle de escritura activa la transacción en el puente.

### 7.3 Flujo de lectura

1. `SET_ADDR` con la dirección de 32 bits.
2. `READ`. El puente lanza la lectura al entrar en IR = 2 y el resultado queda en DR2.
3. Capturar DR2 después de que el puente complete la transacción. El TCL no añade una espera explícita. En la prueba de 6000 pares escritura-lectura con retardos de 0 a 0.1 s no se observaron lecturas con el valor anterior. Esa prueba no cubre lecturas consecutivas sin escritura intermedia.

### 7.4 Estado del puente

Leer la dirección `0xFFFFFFF0` (con el flujo de lectura de §7.3) devuelve:

| Bit | Nombre | Descripción |
|-----|--------|-------------|
| 0 | `busy` | Hay una transacción en vuelo |
| 1 | `queue_full` | Hay un comando en cola. No enviar otro, o se descartará |
| 2 | `overrun` | Sticky: se descartó al menos un comando desde el último reset |

**Regla del host:** escribir solo cuando `queue_full = 0`. Los comandos interactivos `write` y `read` de `jtag_fpga.py` lo verifican automáticamente antes de cada envío. `consola.py` no lo verifica: espacia los accesos con una pausa de 10 ms.

### 7.5 Ancho de datos

El ancho del dato vJTAG es de 32 bits (parámetro `DW` de `vjtag_interface` y `vjtag_bus_bridge`). Los scripts del host aceptan `-dw` con valores 8, 16, 32 o 64 para pruebas. El valor por defecto es 32, justificado en `results.md` §8.

---

## 8. Host

### 8.1 Servidor (`jtag_server.tcl`)

Se ejecuta con `quartus_stp -t jtag_server.tcl <data_width> <target_device>`. Abre un socket TCP en el puerto 2540 y detecta el USB-Blaster automáticamente.

### 8.2 Cliente (`jtag_fpga.py`)

| Comando | Descripción |
|---------|-------------|
| `write <addr> <value>` | SET_ADDR + WRITE, después de esperar cola libre |
| `read <addr> <expected>` | SET_ADDR + READ + comparación, después de esperar cola libre |
| `status` | Muestra `busy`, `queue_full` y `overrun` |
| `verbose <quiet\|normal\|debug>` | Ajusta el nivel de logging |
| `history`, `exit` | Historial y salida |

Opciones: `-dw <8|16|32|64>` (ancho de datos), `-q` (solo errores), `-v` (debug).