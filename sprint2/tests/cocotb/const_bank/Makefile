SIM ?= verilator
TOPLEVEL_LANG ?= verilog

VERILOG_SOURCES += $(PWD)/../../../src/alu_types_pkg.sv
VERILOG_SOURCES += $(PWD)/../../../src/const_bank.sv

TOPLEVEL := const_bank
MODULE := test_const_bank

include $(shell cocotb-config --makefiles)/Makefile.sim
