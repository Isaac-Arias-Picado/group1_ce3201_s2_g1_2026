# Interfaz de Comunicación FPGA–JTAG mediante Virtual JTAG

## Descripción general

Este proyecto implementa una interfaz de comunicación bidireccional y parametrizable entre un PC host y una FPGA Cyclone V, usando el IP Virtual JTAG (vJTAG) y un pequeño puente TCP. La implementación de referencia está construida alrededor de la tarjeta DE10-Standard y de los archivos de esta carpeta:

- [1] `vjtag_interface.sv`: lógica de hardware del decodificador de instrucciones y del comportamiento de los registros de dirección y datos
- [2] `vjtag_demo_top.sv`: diseño top-level de la FPGA que conecta el núcleo vJTAG con la lógica interna (demo independiente)
- [3] `jtag_server.tcl`: servidor de Quartus que expone las operaciones JTAG mediante un socket TCP
- [4] `jtag_fpga.py`: cliente en Python que envía comandos de lectura/escritura por el socket

La interfaz también se reutiliza como enlace con el host del sistema de procesamiento de imágenes del Sprint 3 de CE-3201 (ver [Integración en el Sprint 3](#integración-en-el-sprint-3-procesamiento-de-imágenes)), donde opera con `DW = 32`.

El diseño de hardware actual soporta:

- Escritura de direcciones de 32 bits
- Ancho de datos parametrizable (`DW`): 16 en la demo independiente, 32 en el Sprint 3
- Operaciones de escritura a registros de la FPGA
- Lectura de valores de estado de la FPGA mediante una dirección seleccionada
- Un espacio de instrucciones de 2 bits con un estado adicional para actualizar la dirección

## Requisitos previos

- **Sistema operativo**: Windows o una distribución de Linux soportada por Intel Quartus.
- **Python**: Python 3.6 o superior (el script cliente usa f-strings para dar formato).
- **Quartus Prime**: una instalación funcional de Quartus Prime (Lite, Standard o Pro). El ejecutable `quartus_stp` debe estar en el PATH para correr el servidor TCL.
- **IP Virtual JTAG**: el proyecto requiere un núcleo Virtual JTAG generado. Use el IP Catalog de Quartus para generar una instancia de Altera Virtual JTAG. Guarde el componente y asegúrese de que el archivo `.qip` resultante esté agregado a los archivos del proyecto. El ancho de datos configurado en el IP debe coincidir con el parámetro `DW` de sus módulos Verilog.

## Arquitectura del sistema

El host y la FPGA se comunican a través de una pila que abarca un cliente de terminal en Python, un socket TCP local, el demonio JTAG de Quartus y la conexión física USB-Blaster.

```mermaid
sequenceDiagram
    participant Client as Cliente Python (jtag_fpga.py)
    participant Server as Servidor TCL (jtag_server.tcl)
    participant vJTAG as IP Virtual JTAG
    participant HW as Lógica FPGA (vjtag_interface.sv)

    Client->>Server: Petición TCP (ej. WRITE <addr_bin> <data_bin>)
    Server->>vJTAG: Operaciones de shift JTAG (IR = 3, DR = addr)
    Server->>vJTAG: Operaciones de shift JTAG (IR = 1 o 2, DR = data)
    vJTAG->>HW: Activa virtual_state_sdr / virtual_state_udr
    HW-->>vJTAG: Captura data_in en virtual_state_cdr (si es READ)
    vJTAG-->>Server: Lectura por shift JTAG (contenido de DR)
    Server-->>Client: Respuesta TCP (cadena hexadecimal)
```

## Diseño de hardware

El top-level independiente en `vjtag_demo_top.sv` usa `DW` de 16 y `AW` de 32. Crea una instancia de vJTAG y conecta sus señales a `vjtag_interface`.

El mapa de registros de ejemplo es:

* `0x0000_0000`: `counter`
* `0x0000_0004`: `scratchpad`
* `0x0000_0008`: lectura de `SW`
* por defecto: `0xDEAD`

El diseño incluye un contador controlado por los botones de la DE10-Standard y un pulso de 1 Hz. Una ruta dedicada `configure` escribe `jtag_data` en este contador cuando está activa.

## Mapeo actual de instrucciones JTAG

La implementación en SystemVerilog usa un IR de 2 bits con cuatro estados definidos en `vjtag_interface.sv`:

```sv
typedef enum logic [1:0] {
    BYPASS   = 2'b00,
    WRITE    = 2'b01,
    READ     = 2'b10,
    SET_ADDR = 2'b11
} jtag_ir_state_t;
```

El comportamiento es:

* `SET_ADDR`: desplaza una dirección de 32 bits hacia `DR_ADDR` en `v_sdr`
* `WRITE`: desplaza el dato a escribir hacia `DR1` en `v_sdr`
* `READ`: captura `data_in` en `DR2` en `v_cdr`, desplazando los datos en `v_sdr` cuando se necesita
* `BYPASS`: mantiene el registro de bypass de 1 bit

Cuando ocurre `udr` con `ir_state == WRITE`, el módulo actualiza `data_out` desde `DR1`. También invierte `jtag_write_toggle` para marcar un evento de escritura a la lógica circundante de la FPGA.

## Protocolo de software

El servidor y el cliente usan un formato de petición basado en cadenas binarias sobre un socket TCP en el puerto `2540`.

### Servidor TCL

`jtag_server.tcl` usa un servidor de sockets que soporta dos comandos:

* `WRITE <dirección-binaria-32-bits> <patrón-de-bits-del-ancho-de-datos>`
* `READ <dirección-binaria-32-bits>`

El servidor ejecuta esta secuencia:

1. Abre el dispositivo vJTAG.
2. Fija la dirección actual con `IR = 3` y desplaza una dirección de 32 bits hacia el registro de dirección.
3. Para escrituras, fija `IR = 1` y desplaza el dato hacia `DR1`.
4. Para lecturas, fija `IR = 2` y lee `DR2` con `device_virtual_dr_shift -value_in_hex`.
5. Cierra el dispositivo.

El cliente Python envía la dirección y el valor como cadenas binarias de ancho completo. El servidor espera exactamente el ancho codificado en la variable Tcl `VJTAG_DATA_WIDTH`, que se toma del primer argumento de línea de comandos (por defecto: 8 bits).

### Cliente Python

`jtag_fpga.py` acepta el ancho de datos con `-dw` / `--data_width` y soporta:

* `write <dirección> <valor>`
* `read <dirección> <valor_esperado>`
* `verbose <quiet|normal|debug>`
* `history`
* `exit`

El cliente convierte los argumentos numéricos con `int(arg, 0)`. Envía las escrituras como una cadena de bits binaria mediante:

```python
bin_addr = format(address, f'0{ADDR_WIDTH}b')
bin_data = format(int_value_to_write, f'0{DATA_WIDTH}b')
request = f"WRITE {bin_addr} {bin_data}\n"
```

Para las lecturas, el servidor devuelve una cadena hexadecimal. El cliente la convierte de vuelta con `int(response_hex, 16)`.

## Requisitos de configuración

Los siguientes valores deben coincidir:

1. El parámetro `DW` en `vjtag_interface.sv`
2. El parámetro `DW` usado en la instancia top-level de la FPGA (`vjtag_demo_top.sv` o `top_level.sv` del Sprint 3)
3. El ancho del registro de datos de usuario del Virtual JTAG en Quartus
4. El valor `VJTAG_DATA_WIDTH` usado por `jtag_server.tcl`
5. El `-dw` / `--data_width` pasado a `jtag_fpga.py`

| Proyecto | `DW` | `AW` | Inicio del servidor | Inicio del cliente |
| :--- | :--- | :--- | :--- | :--- |
| Demo independiente | 16 | 32 | `quartus_stp -t jtag_server.tcl 16` | `python3 jtag_fpga.py -dw 16` |
| Sprint 3 | 32 | 32 | `quartus_stp -t jtag_server.tcl 32` | `py jtag_fpga.py -dw 32` |

## Configuración práctica

### 1. Agregar los archivos de diseño a Quartus

Genere el IP Virtual JTAG y agregue su archivo QIP al proyecto de Quartus:

1. En el **IP Catalog** de Quartus, busque `jtag` y seleccione **Altera Virtual JTAG**.

    ![Paso 1: Seleccionar Altera Virtual JTAG desde el IP Catalog](img/vjtag_setup0.png)

2. En el IP Parameter Editor, fije **Instruction Register Width** en `2` para que coincida con la codificación de instrucciones de dos bits de este diseño. Deje habilitado **Automatic Instance Index Assignment**.

    ![Paso 2: Configurar el ancho del registro de instrucciones del Virtual JTAG](img/vjtag_setup.png)

3. Cree la variación del IP con el nombre de entidad `vjtag`. Guárdela en el directorio del proyecto de Quartus y seleccione el dispositivo y la familia objetivo del proyecto (Cyclone V para el ejemplo de la DE10-Standard). Confirme la configuración, luego seleccione **Generate HDL** y **Finish** en el IP Parameter Editor.

    ![Paso 3: Nombrar y guardar la variación del IP vJTAG](img/vjtag_setup1.png)

4. Agregue el archivo QIP generado al proyecto. En Quartus, abra **Project > Add/Remove Files in Project**, busque `vjtag/synthesis/vjtag.qip` dentro del directorio del proyecto y agréguelo. Asegúrese también de que el proyecto incluya el top-level y `vjtag_interface.sv`.

    Si prefiere editar el `.qsf` directamente, la asignación equivalente (cuando el IP se genera en el directorio del proyecto) es:

    ```tcl
    set_global_assignment -name QIP_FILE vjtag/synthesis/vjtag.qip
    ```

    Mantenga la carpeta del IP generado y su contenido juntos; el QIP hace referencia a archivos dentro de esa carpeta.

### 2. Compilar y programar la FPGA

Compile el proyecto y cárguelo en la FPGA DE10-Standard usando Quartus o el programador de la tarjeta.

### 3. Iniciar el puente TCP

Abra una terminal donde `quartus_stp` esté disponible y ejecute (en Windows puede que necesite buscar la ruta de instalación de Quartus):

```bash
quartus_stp -t jtag_server.tcl 16
```

Si el script se inicia sin argumento, usa por defecto el modo de 8 bits. Use `32` para el diseño del Sprint 3.

### 4. Ejecutar el cliente Python

```bash
python3 jtag_fpga.py -dw 16
```

Luego puede emitir comandos como:

```text
write 0x00000000 0x1234
read 0x00000000 0x1234
verbose debug
history
exit
```

## Comportamiento de ejemplo

En el diseño de ejemplo independiente:

* `write 0x00000004 0xA5A5` almacena el valor en el `scratchpad` de la FPGA
* `read 0x00000000` devuelve el valor actual de `counter`
* `read 0x00000008` lee el valor actual de los interruptores de hardware
* `read 0x0000000C` devuelve `0xDEAD` porque la dirección no está mapeada

Si la dirección no se reconoce, la lógica de `vjtag_demo_top.sv` devuelve `0xDEAD` por defecto.

## Integración en el Sprint 3 (Procesamiento de Imágenes)

En el Sprint 3 la interfaz vJTAG deja de ser una demo independiente: es el maestro orientado al host de un sistema completo de procesamiento de imágenes. El host envía una imagen en escala de grises de 128x128 por JTAG, la FPGA la almacena en RAM, la binariza con una FSM + ALU (`custom_logic`) y el host lee el resultado.

### Ruta de datos

```text
Host Python ──TCP:2540──> jtag_server.tcl ──USB-Blaster──> IP vJTAG
    └─> vjtag_interface  (dominio tck: SET_ADDR / WRITE / READ / BYPASS)
        └─> vjtag_bus_bridge  (cola + sincronizadores de 3 FF, tck -> CLOCK_50)
            └─> bus_arbiter  (ready/valid; vJTAG tiene prioridad fija sobre la FSM)
                └─> mmio_router  (RAM, Regfile, LED/HEX, Control Regs; RAZ/WI)
                    └─ custom_logic (FSM de binarización) <-> hw_timer (watchdog)
```

Puntos clave:

* **Cruce de dominios de reloj:** `vjtag_interface` corre en `tck`; el resto del sistema corre en `CLOCK_50`. `vjtag_bus_bridge` traslada las transacciones usando una cola y sincronizadores de 3 flip-flops.
* **Arbitraje:** el árbitro da prioridad fija a vJTAG, excepto que la FSM retiene el bus (`fsm_locked`) mientras está en medio de una transacción.
* **Accesos no mapeados:** el `mmio_router` devuelve cero en las lecturas (RAZ) e ignora las escrituras (WI), reemplazando el valor por defecto `0xDEAD` de la demo independiente.
* **Watchdog:** un `hw_timer` de 32 bits aborta el procesamiento y levanta la bandera sticky `timeout` si la FSM se cuelga.

### Mapa de memoria del Sprint 3

| Rango (Hex) | Destino | Descripción |
| :--- | :--- | :--- |
| `0x00000–0x0FFFF` | RAM (entrada) | Imagen original de 128x128, un píxel por palabra de 32 bits |
| `0x10000–0x1FFFF` | RAM (salida) | Imagen binarizada |
| `0x20000–0x2007C` | Regfile | x0 (cero) a x31. x1=input_base, x2=output_base, x3=pixel, x4=TH, x5=count |
| `0x30000` | LEDR | 10 LEDs |
| `0x30004` | HEX | 6 displays de 7 segmentos |
| `0x40000` | CTRL | Bit 0: start, Bit 1: soft_reset |
| `0x40004` | STATUS | Bit 0: busy, Bit 1: done (sticky), Bit 2: timeout (sticky) |
| `0x40008` | TIMER_LIMIT | Límite de ciclos del watchdog |
| `0x4000C` | THRESHOLD | Umbral de binarización |

### Ejecución end-to-end

1. Compile el proyecto en Quartus y programe la FPGA (`.sof`).
2. Inicie el servidor TCL con un ancho de datos de 32 bits:

    ```bash
    cd scripts
    quartus_stp -t jtag_server.tcl 32
    ```

3. En otra terminal, inicie la consola del Sprint 3 (`consola.py`) y procese una imagen desde su prompt:

    ```bash
    py consola.py
    ```

    ```text
    Sprint3> image ruta/a/imagen.jpg 128 500000
    ```

    Consulte [Uso de la consola del Sprint 3](#uso-de-la-consola-del-sprint-3-consolapy) más abajo para ver todos los comandos.

### Uso de la consola del Sprint 3 (`consola.py`)

`consola.py` es la herramienta interactiva del host para el Sprint 3. Importa `jtag_fpga.py` (mantenga ambos archivos en la misma carpeta), se conecta al servidor TCL en `localhost:2540` y muestra un prompt `Sprint3>`. El servidor TCL debe estar corriendo (`quartus_stp -t jtag_server.tcl 32`) y la FPGA programada; de lo contrario, la consola indica que no pudo conectarse y termina.

**Dependencias adicionales de Python:** `numpy`, `Pillow` y `matplotlib` (`pip install numpy pillow matplotlib`).

```bash
cd scripts
py consola.py
```

Al iniciar imprime la lista de comandos y el mapa MMIO. Los comandos disponibles son:

| Comando | Descripción | Ejemplo |
| :--- | :--- | :--- |
| `write <addr> <valor>` | Escribe un valor de 32 bits en una dirección MMIO. Los números aceptan decimal o hexadecimal con `0x`. | `write 0x30000 255` |
| `read <addr> [esperado]` | Lee una dirección y la muestra en hexadecimal y decimal. Si se da `esperado`, imprime `MATCH` o `MISMATCH`. | `read 0x40004` |
| `image <ruta> <th> <timer>` | Ejecuta el flujo completo sobre una imagen: configurar, subir, procesar, leer, verificar y graficar. | `image test.png 128 500000` |
| `exit` | Cierra la conexión y sale (Ctrl+C también funciona). | `exit` |

**Displays HEX (`0x30004`).** Los seis displays muestran dígitos decimales, por lo que la consola hace la conversión por usted:

* `write 0x30004 1234` (decimal simple) se convierte a BCD antes de enviarse.
* `write 0x30004 0x123456` (con `0x`) se envía como valor BCD crudo, sin conversión.
* `read 0x30004` imprime el valor decimal decodificado junto con la palabra cruda; un valor `esperado` sin `0x` también se interpreta como decimal.

**Ejemplos de control manual:**

```text
Sprint3> write 0x30000 0x3FF        # enciende los 10 LEDs
Sprint3> write 0x30004 4321         # muestra 4321 en los displays HEX
Sprint3> write 0x4000C 128          # fija el umbral
Sprint3> write 0x40000 1            # inicia (bit 0)
Sprint3> read 0x40004               # STATUS: bit 0 busy, bit 1 done, bit 2 timeout
Sprint3> read 0x20014               # x5 (contador de píxeles)
```

**Qué hace `image <ruta> <th> <timer>`:**

1. Carga la imagen, la convierte a escala de grises y la redimensiona a 128x128 (16384 píxeles).
2. Escribe la configuración: `x1` (`0x20004`) = base de entrada `0x00000`, `x2` (`0x20008`) = base de salida `0x10000`, `THRESHOLD` (`0x4000C`) = `<th>`, `TIMER_LIMIT` (`0x40008`) = `<timer>`.
3. Sube cada píxel a la RAM de entrada (`0x00000 + 4*i`).
4. Escribe `1` en `CTRL` (`0x40000`) para iniciar el procesamiento.
5. Consulta `STATUS` cada 0.1 s hasta que `done` (bit 1) o `timeout` (bit 2) se active.
6. Lee la RAM de salida (`0x10000 + 4*i`). Si hubo `timeout`, lee `x5` para saber cuántos píxeles se procesaron y rellena el resto con blanco (255).
7. Si el procesamiento terminó, compara contra el resultado esperado (`255` si el píxel >= umbral, de lo contrario `0`) e imprime `EXITO` o el número de píxeles que no coinciden.
8. Abre una ventana de Matplotlib con las imágenes de entrada y salida lado a lado.

**Notas:**

* Cada acceso JTAG va seguido de una pausa de 10 ms (`JTAG_DELAY`), por lo que subir y leer los 16384 píxeles toma varios minutos. El progreso se imprime cada 2048 píxeles.
* `<timer>` es el límite del watchdog en ciclos de reloj. Si aparece `¡TIMEOUT detectado!`, ejecute de nuevo con un valor mayor.
* La consola usa `jtag_fpga.write_value_to_fpga` / `read_value_from_fpga`, por lo que el ancho de datos configurado en `jtag_fpga.py` debe ser de 32 bits, igual que el servidor y el hardware (ver [Requisitos de configuración](#requisitos-de-configuración)). El cliente de bajo nivel sigue disponible con `py jtag_fpga.py -dw 32`.

### Notas de configuración del Sprint 3

* El IP vJTAG usa un Instruction Register Width de 2 y un ancho de datos dinámico (32 bits).
* `top_level.sv` (en `src/`) es el top-level de Quartus; el `.qsf` lista todos los archivos `.sv` y las asignaciones de pines de la DE10-Standard.
* `top_level.sv` usa `ifdef SIMULATION` para no instanciar el IP de Altera en Questa; en su lugar se usan puertos de simulación.
* Pruebas: 46 tests unitarios en cocotb (`bus_arbiter`, `ram_128kb`, `regfile_32`, `custom_logic`, ...) y 62 tests de integración en Questa (`bus_arbiter`, `hw_timer`, `custom_logic`, `top_level`). Ver `docs/` para `ICD.md`, `architecture.md`, `testplan.md` y `results.md`.

## Solución de problemas

### Desajuste en el ancho de datos

Verifique que todos los siguientes coincidan:

* `DW` en el top-level (`vjtag_demo_top.sv` o `top_level.sv`)
* `DW` en `vjtag_interface.sv`
* Ancho del registro de datos del Virtual JTAG en Quartus
* `VJTAG_DATA_WIDTH` en `jtag_server.tcl`
* `--data_width` en `jtag_fpga.py`

### Estado de IR incorrecto o no se devuelven datos

Verifique que la instancia vJTAG exponga correctamente `ir_in`, `virtual_state_cdr`, `virtual_state_sdr`, `virtual_state_udr` y `tck`. Compruebe que la lógica de `vjtag_interface.sv` reciba los valores esperados en los flancos del reloj JTAG.

### La dirección no se actualiza

El registro de dirección solo se actualiza cuando `ir_state == SET_ADDR` y `v_sdr` está activo. Confirme que el servidor TCL emita `IR = 3` antes de desplazar los bits de la dirección.

### Conexión rechazada

El cliente Python no puede conectarse si el servidor TCL no está corriendo o si el puerto esperado no está disponible. Asegúrese de que `quartus_stp` esté iniciado y de que el servidor escuche en el puerto `2540`.

### Sprint 3: el procesamiento nunca termina

Lea `STATUS` (`0x40004`): si el bit 2 (`timeout`) está activo, el watchdog abortó la ejecución. Aumente `TIMER_LIMIT` (`0x40008`), active `soft_reset` en `CTRL` y vuelva a iniciar. Confirme también que el umbral se escribió en `0x4000C` antes de `start`.

## Notas

La ruta de direcciones y la ruta de datos son explícitas. Deben mantenerse sincronizadas entre el hardware y el software.

## Referencias

[1] `vjtag_interface.sv` — decodificación de instrucciones y lógica de los registros de dirección y datos.

[2] `vjtag_demo_top.sv` — diseño top-level de la FPGA y mapa de registros (demo independiente).

[3] `jtag_server.tcl` — puente TCP de Quartus que accede a la interfaz vJTAG.

[4] `jtag_fpga.py` — cliente Python que envía peticiones de lectura/escritura al puente de la FPGA.
