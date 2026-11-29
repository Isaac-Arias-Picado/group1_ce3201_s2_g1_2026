# =============================================================================
# Cocotb + Verilator para test E2E (AC 11)
# Ubicación: sprint4/tests/cocotb/e2e/
# Uso:
#   make sim        → corre las pruebas de sistema
#   make clean
# =============================================================================

SIM           ?= verilator
TOPLEVEL_LANG ?= verilog

# e2e → cocotb → tests → sprint4
SPRINT4_ROOT := $(CURDIR)/../../..
SPRINT1_ROOT := $(SPRINT4_ROOT)/../sprint1
SPRINT3_ROOT := $(SPRINT4_ROOT)/../sprint3

VERILOG_SOURCES = \
    $(SPRINT4_ROOT)/src/bus_pkg.sv \
    $(SPRINT1_ROOT)/src/alu_types_pkg.sv \
    $(SPRINT4_ROOT)/src/cpu_pkg.sv \
    $(SPRINT3_ROOT)/src/register_nb.sv \
    $(SPRINT3_ROOT)/src/regfile_32.sv \
    $(SPRINT1_ROOT)/src/alu.sv \
    $(SPRINT4_ROOT)/src/alu_rv32i.sv \
    $(SPRINT4_ROOT)/src/control_unit.sv \
    $(SPRINT4_ROOT)/src/datapath.sv \
    $(SPRINT4_ROOT)/src/rv32i_cpu.sv \
    $(SPRINT4_ROOT)/src/bus_arbiter.sv \
    $(SPRINT4_ROOT)/src/mmio_router.sv \
    $(SPRINT4_ROOT)/src/ram_m10k.sv \
    $(SPRINT3_ROOT)/src/control_regs.sv \
    $(SPRINT4_ROOT)/src/control_regs_rv32i.sv \
    $(SPRINT4_ROOT)/src/cpu_step_adapter.sv \
    $(SPRINT4_ROOT)/src/system_top.sv \
    $(CURDIR)/tb_top.sv

COMPILE_ARGS += -I$(SPRINT4_ROOT)/src -I$(SPRINT3_ROOT)/src
EXTRA_ARGS   += --timing -Wno-fatal -Wno-lint -Wno-UNUSEDSIGNAL \
                -Wno-PINCONNECTEMPTY -Wno-IMPORTSTAR -Wno-UNDRIVEN \
                -Wno-EOFNEWLINE -Wno-WIDTHEXPAND -Wno-DECLFILENAME \
                -Wno-VARHIDDEN -Wno-CASEINCOMPLETE -Wno-TIMESCALEMOD \
                --public-flat-rw

TOPLEVEL = tb_top

# Re-generar la imagen si img_gen.py cambia
$(CURDIR)/img_reduced.hex: $(CURDIR)/img_gen.py
	cd $(CURDIR) && python3 img_gen.py

.PHONY: gen_image
gen_image:
	cd $(CURDIR) && python3 img_gen.py

.DEFAULT_GOAL := sim
sim: gen_image
COCOTB_TEST_MODULES := test_e2e

include $(shell cocotb-config --makefiles)/Makefile.sim