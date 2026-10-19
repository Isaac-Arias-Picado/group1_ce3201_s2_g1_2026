SIM ?= verilator
TOPLEVEL_LANG ?= verilog

RTL = ../../../src

VERILOG_SOURCES += $(RTL)/alu_types_pkg.sv
VERILOG_SOURCES += $(RTL)/alu.sv
VERILOG_SOURCES += $(RTL)/register_nb.sv
VERILOG_SOURCES += $(RTL)/regfile_32.sv
VERILOG_SOURCES += $(RTL)/custom_logic.sv

TOPLEVEL := custom_logic
COCOTB_TEST_MODULES := test_custom_logic

PYTHONPATH := $(CURDIR):$(PYTHONPATH)
export PYTHONPATH

EXTRA_ARGS += --trace --trace-structs

include $(shell cocotb-config --makefiles)/Makefile.sim