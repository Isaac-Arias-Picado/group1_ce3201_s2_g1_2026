SIM ?= verilator
TOPLEVEL_LANG ?= verilog

VERILOG_SOURCES += $(CURDIR)/../../../src/hex_display.sv

TOPLEVEL := hex_display
COCOTB_TEST_MODULES := test_hex_display

EXTRA_ARGS += --trace --trace-structs

include $(shell cocotb-config --makefiles)/Makefile.sim
