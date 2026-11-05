SIM ?= verilator
TOPLEVEL_LANG ?= verilog

VERILOG_SOURCES += $(CURDIR)/../../../src/bus_pkg.sv
VERILOG_SOURCES += $(CURDIR)/../../../src/bus_arbiter.sv

TOPLEVEL := bus_arbiter
COCOTB_TEST_MODULES := test_bus_arbiter

EXTRA_ARGS += --trace --trace-structs

include $(shell cocotb-config --makefiles)/Makefile.sim