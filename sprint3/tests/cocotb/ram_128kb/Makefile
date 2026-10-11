SIM ?= verilator
TOPLEVEL_LANG ?= verilog

VERILOG_SOURCES += $(CURDIR)/../../../src/ram_128kb.sv

TOPLEVEL := ram_128kb
COCOTB_TEST_MODULES := test_ram_128kb

EXTRA_ARGS += --trace --trace-structs

include $(shell cocotb-config --makefiles)/Makefile.sim