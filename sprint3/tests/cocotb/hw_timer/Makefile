SIM ?= verilator
TOPLEVEL_LANG ?= verilog

VERILOG_SOURCES += $(CURDIR)/../../../src/hw_timer.sv

TOPLEVEL := hw_timer
COCOTB_TEST_MODULES := test_hw_timer

EXTRA_ARGS += --trace --trace-structs

include $(shell cocotb-config --makefiles)/Makefile.sim