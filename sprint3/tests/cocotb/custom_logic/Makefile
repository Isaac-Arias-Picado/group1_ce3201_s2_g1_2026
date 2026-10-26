SIM ?= verilator
TOPLEVEL_LANG ?= verilog

# Ruta para los archivos del Sprint 1 (ALU)
RTL_SPRINT1 = ../../../../sprint1/src
# Ruta para los archivos del Sprint 3
RTL_SPRINT3 = ../../../src

VERILOG_SOURCES += $(RTL_SPRINT1)/alu_types_pkg.sv
VERILOG_SOURCES += $(RTL_SPRINT1)/alu.sv
VERILOG_SOURCES += $(RTL_SPRINT3)/register_nb.sv
VERILOG_SOURCES += $(RTL_SPRINT3)/regfile_32.sv
VERILOG_SOURCES += $(RTL_SPRINT3)/custom_logic.sv

TOPLEVEL := custom_logic
COCOTB_TEST_MODULES := test_custom_logic

PYTHONPATH := $(CURDIR):$(PYTHONPATH)
export PYTHONPATH

EXTRA_ARGS += --trace --trace-structs

include $(shell cocotb-config --makefiles)/Makefile.sim