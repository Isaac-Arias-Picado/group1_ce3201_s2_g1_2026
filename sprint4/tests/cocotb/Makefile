.PHONY: all lint alu bus_arbiter control_unit mmio_router ram_m10k rv32i_cpu rv32i_prof e2e step_clock hex_display hex_view mutation clean

SRC_DIR     := $(CURDIR)/../../src
SPRINT1_SRC := $(CURDIR)/../../../sprint1/src
SPRINT2_SRC := $(CURDIR)/../../../sprint2/src
SPRINT3_SRC := $(CURDIR)/../../../sprint3/src
VJTAG_DIR   := $(CURDIR)/../../../sprint3/blocks/vjtag_interface
PROF_DIR    := $(CURDIR)/../rv32i_prof

CPU_SOURCES := \
    $(SPRINT1_SRC)/alu_types_pkg.sv \
    $(SRC_DIR)/cpu_pkg.sv \
    $(SPRINT3_SRC)/register_nb.sv \
    $(SPRINT3_SRC)/regfile_32.sv \
    $(SPRINT1_SRC)/alu.sv \
    $(SRC_DIR)/alu_rv32i.sv \
    $(SRC_DIR)/control_unit.sv \
    $(SRC_DIR)/datapath.sv \
    $(SRC_DIR)/rv32i_cpu.sv

SYSTEM_SOURCES := \
    $(SRC_DIR)/bus_pkg.sv \
    $(CPU_SOURCES) \
    $(SRC_DIR)/bus_arbiter.sv \
    $(SRC_DIR)/mmio_router.sv \
    $(SRC_DIR)/ram_m10k.sv \
    $(SPRINT3_SRC)/control_regs.sv \
    $(SRC_DIR)/control_regs_rv32i.sv \
    $(SRC_DIR)/cpu_step_adapter.sv \
    $(SRC_DIR)/system_top.sv

all: lint alu bus_arbiter control_unit mmio_router ram_m10k rv32i_cpu rv32i_prof e2e step_clock hex_display hex_view

# Lint completo del RTL del sistema: cualquier advertencia detiene make (y el CI)
lint:
	verilator --lint-only -Wall --top-module system_top $(CURDIR)/waivers.vlt $(SYSTEM_SOURCES)
	verilator --lint-only -Wall --top-module hex_display $(SRC_DIR)/hex_display.sv
	verilator --lint-only -Wall --top-module hex_view $(SRC_DIR)/hex_view.sv
	verilator --lint-only -Wall --top-module sync_double_flop $(SPRINT2_SRC)/sync_double_flop.sv
	verilator --lint-only -Wall --top-module edge_detector $(SPRINT2_SRC)/edge_detector.sv
	verilator --lint-only -Wall --top-module reset_bridge $(SPRINT2_SRC)/reset_bridge.sv
	verilator --lint-only -Wall --top-module vjtag_interface $(VJTAG_DIR)/vjtag_interface.sv
	verilator --lint-only -Wall --top-module vjtag_bus_bridge $(SPRINT3_SRC)/vjtag_bus_bridge.sv
	verilator --lint-only -Wall --timing -Wno-DECLFILENAME -Wno-UNUSEDPARAM -Wno-UNUSEDSIGNAL \
	    --top-module step_clock $(SPRINT2_SRC)/sync_double_flop.sv $(SPRINT2_SRC)/edge_detector.sv \
	    step_clock/altclkctrl_model.sv $(SRC_DIR)/step_clock.sv

alu:
	$(MAKE) -C alu

bus_arbiter:
	$(MAKE) -C bus_arbiter

control_unit:
	$(MAKE) -C control_unit

mmio_router:
	$(MAKE) -C mmio_router

ram_m10k:
	$(MAKE) -C ram_m10k

rv32i_cpu:
	$(MAKE) -C rv32i_cpu

rv32i_prof:
	$(MAKE) -C $(PROF_DIR) test_cpu TOPLEVEL=rv32i_cpu VERILOG_SOURCES="$(CPU_SOURCES)"

e2e:
	$(MAKE) -C e2e

step_clock:
	$(MAKE) -C step_clock

hex_display:
	$(MAKE) -C hex_display

hex_view:
	$(MAKE) -C hex_view

# Validacion de las pruebas por mutacion (no forma parte de all: tarda y trabaja sobre una copia)
mutation:
	python3 ../mutation/mutate_check.py

clean:
	@for d in alu bus_arbiter control_unit mmio_router ram_m10k rv32i_cpu e2e step_clock hex_display hex_view; do \
	    $(MAKE) -C $$d clean; \
	done
	$(MAKE) -C $(PROF_DIR) clean
