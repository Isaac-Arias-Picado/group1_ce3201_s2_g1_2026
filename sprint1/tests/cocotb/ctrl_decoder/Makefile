SIM ?= verilator
TOPLEVEL_LANG ?= verilog

VERILOG_SOURCES += $(PWD)/../../../src/alu_types_pkg.sv
VERILOG_SOURCES += $(PWD)/../../../src/ctrl_decoder.sv

TOPLEVEL := ctrl_decoder
MODULE := test_ctrl_decoder

include $(shell cocotb-config --makefiles)/Makefile.sim
