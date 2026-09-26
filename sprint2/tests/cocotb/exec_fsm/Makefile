SIM ?= verilator
TOPLEVEL_LANG ?= verilog

VERILOG_SOURCES += $(CURDIR)/../../../src/exec_fsm.sv

TOPLEVEL := exec_fsm
MODULE := test_exec_fsm

EXTRA_ARGS += --trace --trace-structs

include $(shell cocotb-config --makefiles)/Makefile.sim
