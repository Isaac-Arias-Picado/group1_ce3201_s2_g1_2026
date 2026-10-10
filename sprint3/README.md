# FPGA JTAG Communication Interface via Virtual JTAG

## Overview

This project implements a parameterised, bidirectional communication interface between a host PC and a Cyclone V FPGA using the Virtual JTAG (vJTAG) IP core and a small TCP bridge. The current implementation is a working example built around the DE10-Standard board and the files in this folder:

- [1] `vjtag_interface.sv`: hardware logic for the instruction decoder and the address/data register behaviour
- [2] `vjtag_demo_top.sv`: top-level FPGA design connecting the vJTAG core to the internal logic
- [3] `jtag_server.tcl`: Quartus System Console server that exposes JTAG operations over a TCP socket
- [4] `jtag_fpga.py`: Python client used to issue read/write commands over the socket

The current hardware design supports:

- 32-bit address writes
- Parameterised data width (`DW`, currently set to 16 in the example design)
- Write operations to FPGA registers
- Readback of FPGA state values using a selected address
- A dedicated 2-bit instruction space with an extra address-update state

## Prerequisites

- **Operating System**: Windows or Linux distribution supported by Intel Quartus.
- **Python**: Python 3.6 or newer (the client script relies on f-strings for formatting).
- **Quartus Prime**: A working installation of Quartus Prime (Lite, Standard, or Pro edition). The system path must include the `quartus_stp` executable to run the TCL server.
- **Virtual JTAG IP**: The project requires a generated Virtual JTAG IP core. Use the Quartus IP Catalog to generate an Altera Virtual JTAG IP instance. Save the component and ensure the resulting `.qip` file is added to the project files. The configured data width in the IP settings must match the `DW` parameter in your Verilog modules.

## System Architecture

The host and FPGA communicate through a stack spanning a Python terminal client, a local TCP socket, the Quartus JTAG daemon, and the physical USB-Blaster connection. 

```mermaid
sequenceDiagram
    participant Client as Python Client (jtag_fpga.py)
    participant Server as TCL Server (jtag_server.tcl)
    participant vJTAG as Virtual JTAG IP
    participant HW as FPGA Logic (vjtag_interface.sv)

    Client->>Server: TCP request (e.g., WRITE <addr_bin> <data_bin>)
    Server->>vJTAG: JTAG shift operations (IR = 3, DR = addr)
    Server->>vJTAG: JTAG shift operations (IR = 1 or 2, DR = data)
    vJTAG->>HW: Assert virtual_state_sdr / virtual_state_udr
    HW-->>vJTAG: Capture data_in on virtual_state_cdr (if READ)
    vJTAG-->>Server: JTAG shift readback (DR contents)
    Server-->>Client: TCP response (hex string)

```

## Hardware design

The top-level FPGA design in `vjtag_demo_top.sv` uses a `DW` of 16 and `AW` of 32. It creates a vJTAG instance and connects its signals to `vjtag_interface`.

The example register map is:

* `0x0000_0000`: `counter`
* `0x0000_0004`: `scratchpad`
* `0x0000_0008`: `SW` readback
* default: `0xDEAD`

The design includes a counter driven by hardware buttons on the DE10-Standard and a 1 Hz pulse. A dedicated `configure` path writes `jtag_data` into this counter when active.

## Current JTAG instruction mapping

The SystemVerilog implementation uses a 2-bit IR with four states defined in `vjtag_interface.sv`:

```sv
typedef enum logic [1:0] {
    BYPASS   = 2'b00,
    WRITE    = 2'b01,
    READ     = 2'b10,
    SET_ADDR = 2'b11
} jtag_ir_state_t;

```

The behaviour maps to:

* `SET_ADDR`: shifts a 32-bit address into `DR_ADDR` on `v_sdr`
* `WRITE`: shifts the write payload into `DR1` on `v_sdr`
* `READ`: captures `data_in` into `DR2` on `v_cdr`, shifting data on `v_sdr` when needed
* `BYPASS`: maintains the 1-bit bypass register

When `udr` occurs while `ir_state == WRITE`, the module updates `data_out` from `DR1`. It also toggles `jtag_write_toggle` to mark a write event for the surrounding FPGA logic.

## Software protocol

The server and client use a binary-based request format over a TCP socket on port `2540`.

### TCL server

`jtag_server.tcl` uses a socket server supporting two commands:

* `WRITE <32-bit-address-binary> <data-width-bit-pattern>`
* `READ <32-bit-address-binary>`

The server performs this sequence:

1. Open the vJTAG device.
2. Set the current address via `IR = 3` and shift a 32-bit address into the address register.
3. For writes, set `IR = 1` and shift the data payload to `DR1`.
4. For reads, set `IR = 2` and read back `DR2` using `device_virtual_dr_shift -value_in_hex`.
5. Close the device.

The Python client sends the address and value as full-width binary strings. The server expects the exact width encoded by the Tcl variable `VJTAG_DATA_WIDTH`.

### Python client

`jtag_fpga.py` accepts a data width using `-dw` / `--data_width` and supports:

* `write <address> <value>`
* `read <address> <expected_value>`
* `verbose <quiet|normal|debug>`
* `history`
* `exit`

The client converts numeric arguments with `int(arg, 0)`. It sends writes as a binary bit-string using:

```python
bin_addr = format(address, f'0{ADDR_WIDTH}b')
bin_data = format(int_value_to_write, f'0{DATA_WIDTH}b')
request = f"WRITE {bin_addr} {bin_data}\n"

```

For reads, the server returns a hexadecimal value string. The client converts it back with `int(response_hex, 16)`.

## Configuration requirements

The following values must match:

1. The `DW` parameter in `vjtag_interface.sv`
2. The `DW` parameter used in the top-level FPGA instance in `vjtag_demo_top.sv`
3. The Virtual JTAG user data register width in Quartus
4. The `VJTAG_DATA_WIDTH` value used by `jtag_server.tcl`
5. The `-dw` / `--data_width` passed to `jtag_fpga.py`

The current example uses `DW = 16` and `AW = 32`.

## Practical setup

### 1. Add the design files to Quartus

Generate the Virtual JTAG IP and add its QIP file to the Quartus project:

1. In the Quartus **IP Catalog**, search for `jtag` and select **Altera Virtual JTAG**.

    ![Step 1: Select Altera Virtual JTAG from the IP Catalog](img/vjtag_setup0.png)

2. In the IP Parameter Editor, set **Instruction Register Width** to `2` to match the two-bit instruction encoding used by this design. Leave **Automatic Instance Index Assignment** enabled.

    ![Step 2: Configure the Virtual JTAG instruction register width](img/vjtag_setup.png)

3. Create the IP variation with entity name `vjtag`. Save it in the Quartus project directory and select the project target device and family (Cyclone V for the DE10-Standard example). Confirm the settings, then select **Generate HDL** and **Finish** in the IP Parameter Editor.

    ![Step 3: Name and save the vJTAG IP variation](img/vjtag_setup1.png)

4. Add the generated QIP file to the project. In Quartus, open **Project > Add/Remove Files in Project**, browse to `vjtag/synthesis/vjtag.qip` under the project directory, and add it. Also ensure the project includes `vjtag_demo_top.sv` and `vjtag_interface.sv`.

    If you prefer to edit the `.qsf` directly, the equivalent assignment (when the IP is generated in the project directory) is:

    ```tcl
    set_global_assignment -name QIP_FILE vjtag/synthesis/vjtag.qip
    ```

    Keep the generated IP folder and its contents together; the QIP references files within that folder.

### 2. Compile and programme the FPGA

Compile the project and load it onto the DE10-Standard FPGA target using Quartus or the board programmer.

### 3. Start the TCP bridge

Open a shell where `quartus_stp` is available and run (in Windows you may need to look for Quartus installation path):

```bash
quartus_stp -t jtag_server.tcl 16

```

If the script starts without an argument, it defaults to 8-bit mode.

### 4. Run the Python client

```bash
python3 jtag_fpga.py -dw 16

```

You can then issue commands such as:

```text
write 0x00000000 0x1234
read 0x00000000 0x1234
verbose debug
history
exit

```

## Example behaviour

In the provided example design:

* `write 0x00000004 0xA5A5` stores the value in the FPGA `scratchpad`
* `read 0x00000000` returns the current `counter` value
* `read 0x00000008` reads the current hardware switch value
* `read 0x0000000C` returns `0xDEAD` as the address is unmapped

If the address is not recognised, the `vjtag_demo_top.sv` logic defaults to returning `0xDEAD`.

## Troubleshooting

### Data width mismatch

Check that all of the following agree:

* `DW` in `vjtag_demo_top.sv`
* `DW` in `vjtag_interface.sv`
* Virtual JTAG data register width in Quartus
* `VJTAG_DATA_WIDTH` in `jtag_server.tcl`
* `--data_width` in `jtag_fpga.py`

### Wrong IR state or no data returned

Verify that the vJTAG instance exposes `ir_in`, `virtual_state_cdr`, `virtual_state_sdr`, `virtual_state_udr`, and `tck` correctly. Check that the logic in `vjtag_interface.sv` receives the expected values on the JTAG clock edges.

### Address not updating

The address register updates only when `ir_state == SET_ADDR` and `v_sdr` is active. Confirm that the TCL server issues `IR = 3` before shifting the address bits.

### Connection refusal

The Python client fails to connect if the TCL server is not running or if the expected port is unavailable. Ensure `quartus_stp` is started and the server is listening on port `2540`.

## Notes

The address path and the data path are explicit. They must stay synchronised across hardware and software.

## References

[1] `vjtag_interface.sv` — hardware instruction decode and address/data register logic.

[2] `vjtag_demo_top.sv` — FPGA top-level design and register map.

[3] `jtag_server.tcl` — Quartus System Console TCP bridge that accesses the vJTAG interface.

[4] `jtag_fpga.py` — Python client used to send read/write requests to the FPGA bridge.
