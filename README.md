# Integrantes

* Isaac Andres Arias Picado 2025083674
* Josue Adrian Perez Perez 2025078641

# CE-3201 Taller de Diseño Digital

Repositorio base para los sprints del curso CE-3201 Taller de Diseño Digital. Este repositorio centraliza el código fuente, la documentación y los flujos de integración continua (CI) organizados modularmente por sprints (`sprint0`, `sprint1`, `sprint2`, `sprint3`, `sprint4`).

## Versiones de herramientas

Los resultados de las pruebas dependen de la versión de las herramientas. Las del contenedor están fijadas en el `Dockerfile`; Quartus y Questa o ModelSim se usan localmente en Windows.

| Herramienta | Versión | Dónde |
|---|---|---|
| Ubuntu (imagen base) | 24.04 | `Dockerfile` |
| Verilator | 5.051 (revisión `490bd38`) | `Dockerfile` (`ARG VERILATOR_REV`) |
| Python | 3.12 | `Dockerfile` (paquete de Ubuntu 24.04) |
| cocotb | 2.0.1 | `Dockerfile` |
| pytest / pytest-html | 9.1.1 / 4.2.0 | `Dockerfile` |
| numpy | 2.5.4 | `Dockerfile` |
| Icarus Verilog | paquete de Ubuntu 24.04 (`sprint4` no lo usa) | `Dockerfile` |
| edalize | 0.6.8 | `Dockerfile` |
| Quartus Prime Lite | 25.1 | Windows (síntesis y programación) |
| Questa Altera Starter FPGA Edition | 2025.2 | Windows (`sprint4/tests/sv/`) |
| ModelSim-Intel FPGA Starter Edition | 2020.1 (incluido con Quartus Prime Lite 20.1) | Windows (`tests/sv/` de los sprints anteriores) |

El resumen de Questa (`questa_test_summary.log`) registra la versión del simulador con que se generó.

## Estructura General del Repositorio

* `.devcontainer/`: Configuración del entorno aislado para Verilator y Cocotb.
* `.github/workflows/gatekeeper.yml`: Pipeline de CI automatizado para validación y control de calidad.
* `sprint0/`: Directorio correspondiente al Sprint 0 (Características Eléctricas y Lógica Combinacional):
    * `docs/fpga/` y `docs/params/`: Documentación de la síntesis en la FPGA y de las mediciones físicas en protoboard.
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
    * `quartus/`: Proyecto de Quartus `vjtag_demo_top` (`.qpf`, `.qsf`, `.sdc`).
    * `src/`: Lógica del sistema (`bus_arbiter.sv`, `mmio_router.sv`, `custom_logic.sv`, `top_level.sv`, etc.).
    * `blocks/`: Bloques reutilizados (`vjtag_interface.sv`, decodificadores BCD).
    * `scripts/`: Servidor TCL (`jtag_server.tcl`) y cliente Python (`jtag_fpga.py`).
    * `tests/cocotb/`: Pruebas unitarias por módulo en cocotb.
    * `tests/sv/`: Testbenches de integración en Questa.
* `sprint4/`: Directorio del Proyecto Final (Microcontrolador RV32I para histograma y binarización):
    * `docs/`: `features.md`, `architecture.md`, `testplan.md`, `results.md` y `evidencia_atributos.md`. `docs/assets/` guarda las figuras de `results.md`: `host/` (capturas del script con el servidor simulado), `ondas/` (formas de onda de Questa), `placa/` (ejecución en la DE10-Standard), `signaltap/` (capturas del analizador) y `timing/` (reporte del camino crítico).
    * `src/`: CPU RV32I multiciclo Harvard (`rv32i_cpu.sv`, `control_unit.sv`, `datapath.sv`, `alu_rv32i.sv`, `cpu_pkg.sv`), sistema (`system_top.sv`, `bus_arbiter.sv`, `mmio_router.sv`, `ram_m10k.sv`, `control_regs_rv32i.sv`, `bus_pkg.sv`), paso a paso (`step_clock.sv`, `cpu_step_adapter.sv`), displays (`hex_display.sv`, `hex_view.sv`) y el top de la placa (`top_level.sv`). Reutiliza por referencia `alu.sv` y `alu_types_pkg.sv` desde `sprint1/src/`, `regfile_32.sv`, `register_nb.sv`, `control_regs.sv` y `vjtag_bus_bridge.sv` desde `sprint3/src/`, `vjtag_interface.sv` desde `sprint3/blocks/vjtag_interface/`, y `sync_double_flop.sv`, `edge_detector.sv` y `reset_bridge.sv` desde `sprint2/src/`.
    * `firmware/`: `firmware.s`, `firmware_sin_hist.s` (solo binarización), linker script y Makefile que genera sus `.hex` y `_pure.hex`.
    * `scripts/`: host en Python. `run_system.py` carga firmware e imagen, da `start`, descarga histograma e imagen de salida y los valida; el cliente `jtag_fpga.py` y el servidor TCL `jtag_server.tcl` se reutilizan desde `sprint3/scripts/`, y `mock_jtag_server.py` reemplaza al servidor en pruebas locales sin placa; `consola.py` es la consola interactiva. Requiere `numpy`, `Pillow` y `matplotlib`, y en Windows `pyreadline3`.
    * `tests/cocotb/`: lint de Verilator, pruebas por módulo (`alu`, `bus_arbiter`, `control_unit`, `mmio_router`, `ram_m10k`, `rv32i_cpu`, `step_clock`, `hex_display`, `hex_view`), testbench del docente (`rv32i_prof`) y prueba de sistema E2E. `make -C sprint4/tests/cocotb` corre todo.
    * `tests/mutation/`: `mutate_check.py`, validación de las pruebas por inyección de defectos (`make -C sprint4/tests/cocotb mutation`, no forma parte de la ejecución completa).
    * `tests/rv32i_prof/`: testbench oficial del docente (28 instrucciones), sin modificar.
    * `tests/sv/`: testbench de sistema en Questa (`tb_system_top.sv`, `run_questa.do`, `parse_logs.py`) y archivos `.do` de formas de onda.
    * `quartus/`: proyecto de Quartus (`top_level.qsf`, `top_level.sdc`), IP del Virtual JTAG (`vjtag.qsys` y `vjtag/`) y el analizador `top_level.stp`.
    * `output_files/`: reportes de síntesis de Quartus Prime 25.1.
* `Dockerfile`: Imagen de contenedor para la ejecución estandarizada en la nube.
* `Makefile`: Orquestador global de tareas para el repositorio.
* `README.md`: Documentación principal del repositorio.

## Entorno de Ejecución

* **Simulación open-source (Verilator, Cocotb):** corre dentro del `.devcontainer/` (Docker), tanto localmente (Docker Desktop + WSL2 en Windows, o Docker nativo en Linux) como en CI, donde GitHub Actions levanta el mismo devcontainer sobre `ubuntu-latest`. No hace falta instalar estas herramientas fuera del contenedor.
* **Questa / ModelSim (obligatorio para los testbenches SystemVerilog, `tests/sv/`):** las instrucciones del curso exigen Questa para esta parte. Corre en Windows nativo, **fuera** del devcontainer; la evidencia del Sprint 4 se generó con Questa Altera Starter FPGA Edition 2025.2 y la de los sprints anteriores con ModelSim-Intel FPGA Starter Edition 2020.1 (instalado junto con Quartus Prime Lite, típicamente en `C:\intelFPGA_lite\<version>\modelsim_ase\win64`). Verifique que `vsim` esté en el `PATH` (`Get-Command vsim` en PowerShell) antes de correr `make simulate_questa`.
* **Síntesis y programación de la FPGA (Quartus Prime, DE10-Standard vía USB-Blaster):** requiere Windows nativo (o Linux nativo con los drivers correspondientes); no corre dentro del devcontainer. A partir del Sprint 3 también se necesita `quartus_stp` en el `PATH` para levantar el servidor JTAG (`jtag_server.tcl`).

## Flujo de Trabajo General

### 1. Verificación Funcional Local (Fase 1)
* Desarrolle los modelos de hardware en SystemVerilog dentro de la carpeta del sprint correspondiente aplicando la restricción de una única sentencia por línea.
* Ejecute los testbenches SystemVerilog de `tests/sv/` con **Questa/ModelSim** — es la herramienta que exigen las instrucciones del sprint para esta parte.
* Ejecute los testbenches de `tests/cocotb/` (Python) con **cocotb sobre Verilator**, dentro del devcontainer.

### 2. Síntesis Local
* Compile los diseños utilizando Quartus Prime Lite en el entorno local.
* En `sprint0`, el script `post_flow.tcl` extrae automáticamente los reportes de temporización y Place & Route hacia su carpeta `output_files/`.

### 3. Integración Continua (Gatekeeper)
Al abrir un *Pull Request*, el workflow `.github/workflows/gatekeeper.yml` ("Verification Gatekeeper") corre automáticamente y bloquea el PR si algún job falla. También corre en los push a `main` y en los tags `v*`; en esos casos, al no haber rama base, evalúa `sprint1` a `sprint4`. Los jobs son:

* **`detect-changes`**: identifica qué carpetas `sprintN/` cambiaron respecto a la rama base, e incluye además cualquier otro sprint que dependa de uno modificado (referencia cruzada por nombre en el código). Solo esos sprints se evalúan en el resto de jobs.
* **`open-source-verification`**: dentro del devcontainer, corre `make -C sprintN/tests/cocotb` para cada sprint afectado. En `sprint4` ese Makefile incluye el lint de Verilator con `-Wall` (cualquier advertencia falla el job), las pruebas por módulo, el testbench del docente y el E2E.
* **`repo-artifact-validation`**: valida que la evidencia local ya subida al repo sea correcta — que `sprintN/tests/sv/questa_test_summary.log` contenga `ERRORS=0`, `WARNINGS=0` y `ALL_TESTS_PASSED`, y que `sprintN/output_files/*_flow.rpt` contenga `Successful` (evidencia de síntesis exitosa en Quartus). En `sprint4` también compara el hash de las fuentes registrado en el resumen con el de las fuentes actuales (`parse_logs.py --verify`): si el RTL, el testbench o el firmware cambiaron, hay que volver a correr Questa. No vuelve a correr Questa ni Quartus en la nube, solo audita lo que cada quien corrió localmente.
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

En los Sprints 3 y 4 el Makefile de `tests/cocotb/` corre todos los módulos de una vez:

```bash
make -C sprint3/tests/cocotb
make -C sprint4/tests/cocotb
```

**Testbench oficial del docente sobre nuestro CPU (sprint4, dentro del devcontainer)** —
el testbench vive en `sprint4/tests/rv32i_prof/` (sin modificar) y, por defecto,
compila el CPU de referencia del docente (`sv/mock_cpu/mock_rv32i_cpu.sv`). Para que
verifique nuestro `rv32i_cpu` hay que pasarle las fuentes con `VERILOG_SOURCES`; el
target `rv32i_prof` del Makefile de `tests/cocotb` ya lo hace:

```bash
make -C sprint4/tests/cocotb rv32i_prof
```

Equivalente manual, desde `sprint4/tests/rv32i_prof/`:

```bash
cd sprint4/tests/rv32i_prof
make test_cpu TOPLEVEL=rv32i_cpu VERILOG_SOURCES="$PWD/../../../sprint1/src/alu_types_pkg.sv $PWD/../../src/cpu_pkg.sv $PWD/../../../sprint3/src/register_nb.sv $PWD/../../../sprint3/src/regfile_32.sv $PWD/../../../sprint1/src/alu.sv $PWD/../../src/alu_rv32i.sv $PWD/../../src/control_unit.sv $PWD/../../src/datapath.sv $PWD/../../src/rv32i_cpu.sv"
```

El resultado esperado es `TESTS=29 PASS=29 FAIL=0 SKIP=0` (28 instrucciones más la
decodificación ilegal) y `30 passed` del dashboard, que queda en
`sprint4/tests/rv32i_prof/results/dashboard_cpu.html` (no se versiona).

Notas:

* Si se ejecuta `make test_cpu` sin `VERILOG_SOURCES`, corre el CPU de referencia del
  docente y también da 29/29, así que el resultado por sí solo no distingue el DUT. Para
  confirmar que se compiló nuestro CPU, la línea de `verilator` del log debe listar
  `datapath.sv` y `rv32i_cpu.sv` de `sprint4/src/` y no `mock_rv32i_cpu.sv`.
* No usar `make -n` sobre estos targets: los `make` recursivos ejecutan igualmente las
  líneas con `$(MAKE)`, entre ellas el `rm -rf results/sim_build`, y el dashboard falla
  por falta de resultados.
* `make -C sprint4/tests/cocotb` (sin target) corre todo: lint de Verilator, los
  módulos, este testbench y el E2E. Es el mismo comando que ejecuta el CI.

`make simulate_questa` (dentro de `tests/sv/`) automatiza los dos primeros
pasos de Questa si dispone de `make` en esa terminal.

## Referencias

[1] Harris, S., & Harris, D. (2015). Digital Design and Computer Architecture: ARM Edition. Morgan Kaufmann.

[2] Cocotb Documentation. Available at: https://docs.cocotb.org/

[3] Altera / Intel FPGA Design Software Documentation. Available at: https://www.altera.com/

[4] GitHub Actions Documentation. Available at: https://docs.github.com/en/actions

[5] Verilator Documentation. https://verilator.org/

[6] Cummings, C. E. (2002). The Fundamentals of Efficient Synthesizable Finite State Machine Design using NC-Verilog and BuildGates. International Cadence Users Group Conference.