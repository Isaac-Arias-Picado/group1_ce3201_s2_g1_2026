SIM ?= verilator
TOPLEVEL_LANG ?= verilog

VERILOG_SOURCES += $(CURDIR)/../../../src/register_16b.sv
VERILOG_SOURCES += $(CURDIR)/../../../src/register_bank.sv

TOPLEVEL := register_bank
MODULE := test_register_bank

include $(shell cocotb-config --makefiles)/Makefile.sim