SIM ?= verilator
TOPLEVEL_LANG ?= verilog

VERILOG_SOURCES += $(CURDIR)/../../../src/ram_m10k.sv

TOPLEVEL := ram_m10k
COCOTB_TEST_MODULES := test_ram_m10k

EXTRA_ARGS += -GDEPTH=16
EXTRA_ARGS += '-GINIT_FILE="$(CURDIR)/init_test.hex"'
EXTRA_ARGS += --trace --trace-structs

include $(shell cocotb-config --makefiles)/Makefile.sim