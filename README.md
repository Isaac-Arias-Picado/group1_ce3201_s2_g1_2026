# Integrantes

* Isaac Andres Arias Picado 2025083674
* Josue Adrian Perez Prez 2025078641

# CE-3201 Taller de Diseño Digital

Repositorio base para los sprints del curso CE-3201 Taller de Diseño Digital. Este repositorio centraliza el código fuente, la documentación y los flujos de integración continua (CI) organizados modularmente por sprints (`sprint0`, `sprint1`, `sprint2`, `sprint3`).

## Estructura General del Repositorio

* `.devcontainer/`: Configuración del entorno aislado para Verilator y Cocotb.
* `.github/workflows/gatekeeper.yml`: Pipeline de CI automatizado para validación y control de calidad.
* `sprint0/`: Directorio correspondiente al Sprint 0 (Características Eléctricas y Lógica Combinacional):
    * `docs/hardware_fisico/`: Documentación y reportes de mediciones físicas en protoboard.
    * `output_files/`: Artefactos y reportes de síntesis extraídos de Quartus.
    * `quartus/`: Configuración del proyecto (`.qsf`) y scripts de post-síntesis (`post_flow.tcl`).
    * `src/`: Modelos SystemVerilog (`parity_checker_structural.sv` y `parity_checker_behavioral.sv`).
    * `tests/`: Makefile unificado y banco de pruebas funcional en Cocotb (`test_parity_checker.py`).
* `sprint1/`: Directorio correspondiente al Sprint 1 (Datapath Parametrizado y Lógica de Control):
    * `docs/`: Documentación técnica del sprint (ALU, top-level, decodificador, banco de constantes).
    * `quartus/`: Proyecto de Quartus (`.qsf`, `timing_constraints.sdc`).
    * `src/`: ALU combinacional parametrizada (`alu.sv`, `alu_types_pkg.sv`) y datapath con multiplexado de visualización (`top_level.sv`).
    * `tests/cocotb/` y `tests/sv/`: Bancos de prueba de la ALU y del datapath.
* `sprint2/`: Directorio correspondiente al Sprint 2 (Datapath Secuencial de 16 bits y Doble FSM):
    * `docs/`: Documentación técnica del sprint (arquitectura, FSMs, plan de pruebas, resultados).
    * `quartus/`: Proyecto de Quartus (`.qsf`, `timing_constraints.sdc`).
    * `src/`: Banco de registros discreto (`register_bank.sv`, `register_16b.sv`), sincronizadores y detector de flancos (`sync_double_flop.sv`, `edge_detector.sv`, `reset_bridge.sv`), FSM de Ensamblaje (`input_fsm.sv`), FSM de Ejecución (`exec_fsm.sv`), reutilizando la ALU del Sprint 1.
    * `tests/cocotb/` y `tests/sv/`: Bancos de prueba por módulo (un subdirectorio de cocotb por bloque).
* `sprint3/`: Directorio correspondiente al Sprint 3 (Procesamiento de imágenes, Custom Logic y Comunicación vJTAG):
    * `docs/`: Documentación técnica del sprint (`ICD.md`, `architecture.md`, `testplan.md`, `results.md`).
    * `quartus/`: Proyecto de Quartus (`.qsf`, `.qpf`) e IP del Virtual JTAG (`vjtag/`).
    * `src/`: Lógica del sistema (`bus_arbiter.sv`, `mmio_router.sv`, `custom_logic.sv`, `top_level.sv`, etc.).
    * `blocks/`: Bloques reutilizados (`vjtag_interface.sv`, decodificadores BCD).
    * `scripts/`: Servidor TCL (`jtag_server.tcl`) y cliente Python (`jtag_fpga.py`).
    * `tests/cocotb/`: Pruebas unitarias por módulo en cocotb.
    * `tests/sv/`: Testbenches de integración en Questa.
* `sprint4/`: Directorio del Proyecto Final (Microcontrolador RV32I multiciclo Harvard con interfaz vJTAG):
    * `docs/`: `features.md`, `architecture.md`, `testplan.md`, `results.md`; evidencia en `docs/assets/`.
    * `src/`: CPU RV32I (`rv32i_cpu.sv`, `control_unit.sv`, `datapath.sv`, `alu.sv`), infraestructura de bus (`bus_arbiter.sv`, `mmio_router.sv`, `bus_pkg.sv`), memorias (`ram_m10k.sv`), registros de control y sistema integrado (`system_top.sv`).
    * `firmware/`: Firmware en ensamblador (`firmware.s`), script de enlace y `Makefile` que genera `firmware.hex` y `firmware_pure.hex`.
    * `scripts/`: Host Python: `run_system.py` (carga de firmware e imagen, ejecución, descarga, validación y gráficas), `jtag_fpga.py` (cliente TCP), `jtag_server.tcl` (servidor JTAG) y `mock_jtag_server.py` (servidor simulado para probar sin la tarjeta).
    * `tests/cocotb/`: Pruebas por módulo y prueba de sistema E2E.
* `Dockerfile`: Imagen de contenedor para la ejecución estandarizada en la nube.
* `Makefile`: Orquestrador global de tareas para el repositorio.
* `README.md`: Documentación principal del repositorio.

## Entorno de Ejecución

* **Simulación open-source (Verilator, Cocotb, Icarus):** corre dentro del `.devcontainer/` (Docker), tanto localmente (Docker Desktop + WSL2 en Windows, o Docker nativo en Linux) como en CI, donde GitHub Actions levanta el mismo devcontainer sobre `ubuntu-latest`. No hace falta instalar estas herramientas fuera del contenedor.
* **Questa / ModelSim (obligatorio para los testbenches SystemVerilog, `tests/sv/`):** las instrucciones del curso exigen Questa para esta parte — Icarus **no** es un sustituto válido, solo se usa como verificación adicional open-source en CI (ver abajo). Corre en Windows nativo, **fuera** del devcontainer; en este repo se usa ModelSim-Intel FPGA Starter Edition (instalado junto con Quartus Prime Lite, típicamente en `C:\intelFPGA_lite\<version>\modelsim_ase\win64`). Verificá que `vsim` esté en el `PATH` (`Get-Command vsim` en PowerShell) antes de correr `make simulate_questa`.
* **Síntesis y programación de la FPGA (Quartus Prime, DE10-Standard vía USB-Blaster):** requiere Windows nativo (o Linux nativo con los drivers correspondientes); no corre dentro del devcontainer. A partir del Sprint 3 también se necesita `quartus_stp` en el `PATH` para levantar el servidor JTAG (`jtag_server.tcl`).

## Flujo de Trabajo General

### 1. Verificación Funcional Local (Fase 1)
* Desarrolle los modelos de hardware en SystemVerilog dentro de la carpeta del sprint correspondiente aplicando la restricción de una única sentencia por línea.
* Ejecute los testbenches SystemVerilog de `tests/sv/` con **Questa/ModelSim** — es la herramienta que exigen las instrucciones del sprint para esta parte, Icarus no la reemplaza.
* Ejecute los testbenches de `tests/cocotb/` (Python) con **cocotb sobre Verilator**, dentro del devcontainer.

### 2. Síntesis Local
* Compile los diseños utilizando Quartus Prime Lite en el entorno local.
* El script `post_flow.tcl` extrae automáticamente los reportes de temporización y Place & Route hacia la carpeta `output_files/` del sprint respectivo.

### 3. Integración Continua (Gatekeeper)
Al abrir un *Pull Request*, el workflow `.github/workflows/gatekeeper.yml` ("Verification Gatekeeper") corre automáticamente y bloquea el PR si algún job falla:

* **`detect-changes`**: identifica qué carpetas `sprintN/` cambiaron respecto a la rama base, e incluye además cualquier otro sprint que dependa de uno modificado (referencia cruzada por nombre en el código). Solo esos sprints se evalúan en el resto de jobs.
* **`open-source-verification`**: dentro del devcontainer, corre `make -C sprintN/tests/sv simulate_icarus` y `make -C sprintN/tests/cocotb` para cada sprint afectado (simulación con herramientas open source: Icarus Verilog y cocotb/Verilator).
* **`repo-artifact-validation`**: valida que la evidencia local ya subida al repo sea correcta — que `sprintN/tests/sv/questa_test_summary.log` contenga `ERRORS=0`, `WARNINGS=0` y `ALL_TESTS_PASSED`, y que `sprintN/output_files/*_flow.rpt` contenga `Successful` (evidencia de síntesis exitosa en Quartus). No vuelve a correr Questa ni Quartus en la nube, solo audita lo que cada quien corrió localmente.
* **`style-and-safety-lint`**: usa Verible (`case-missing-default`) para detectar `case` sin rama `default` (riesgo de inferencia de latches), y un script propio (`.github/scripts/check_line_style.py`) que verifica la regla de una sentencia por línea en todo `sprintN/src/*.sv`.

## Cómo correr las pruebas localmente

**Questa (obligatorio, Windows, fuera del devcontainer)** — es la herramienta
que piden las instrucciones del sprint para los testbenches SystemVerilog:

```powershell
cd sprintN\tests\sv
vsim -c -do run_questa.do -l transcript.log
python parse_logs.py transcript.log   # genera questa_test_summary.log real
```

**cocotb (dentro del devcontainer)** — para los testbenches Python por módulo:

```bash
make -C sprintN/tests/cocotb/<modulo>
```

En el Sprint 3 el Makefile de `tests/cocotb/` corre todos los módulos de una vez:

```bash
make -C sprint3/tests/cocotb
```

**Icarus (opcional, solo replica el check open-source del Gatekeeper)** — *no*
sustituye a Questa, sirve únicamente para adelantar si ese job de CI va a
pasar:

```bash
make -C sprintN/tests/sv simulate_icarus
```

`make simulate_questa` (dentro de `tests/sv/`) automatiza los dos primeros
pasos de Questa si tenés `make` disponible en esa terminal.

## Referencias

[1] Harris, S., & Harris, D. (2015). Digital Design and Computer Architecture: ARM Edition. Morgan Kaufmann.

[2] Cocotb Documentation. Available at: https://docs.cocotb.org/

[3] Altera / Intel FPGA Design Software Documentation. Available at: https://www.altera.com/

[4] GitHub Actions Documentation. Available at: https://docs.github.com/en/actions

[5] Verilator Documentation. https://verilator.org/

[6] Cummings, C. E. (2002). The Fundamentals of Efficient Synthesizable Finite State Machine Design using NC-Verilog and BuildGates. International Cadence Users Group Conference.