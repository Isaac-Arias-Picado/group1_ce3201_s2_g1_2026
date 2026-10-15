SIM ?= verilator
TOPLEVEL_LANG ?= verilog

VERILOG_SOURCES += $(CURDIR)/../../../src/control_regs.sv

TOPLEVEL := control_regs
COCOTB_TEST_MODULES := test_control_regs

EXTRA_ARGS += --trace --trace-structs

include $(shell cocotb-config --makefiles)/Makefile.sim