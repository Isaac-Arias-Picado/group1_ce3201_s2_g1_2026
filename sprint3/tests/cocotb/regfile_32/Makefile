SIM ?= verilator
TOPLEVEL_LANG ?= verilog

VERILOG_SOURCES += $(CURDIR)/../../../src/register_nb.sv
VERILOG_SOURCES += $(CURDIR)/../../../src/regfile_32.sv

TOPLEVEL := regfile_32
COCOTB_TEST_MODULES := test_regfile_32

EXTRA_ARGS += --trace --trace-structs

include $(shell cocotb-config --makefiles)/Makefile.sim