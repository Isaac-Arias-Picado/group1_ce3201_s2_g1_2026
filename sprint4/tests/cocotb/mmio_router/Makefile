SIM ?= verilator
TOPLEVEL_LANG ?= verilog

VERILOG_SOURCES += $(CURDIR)/../../../src/bus_pkg.sv
VERILOG_SOURCES += $(CURDIR)/../../../src/mmio_router.sv

TOPLEVEL := mmio_router
COCOTB_TEST_MODULES := test_mmio_router

EXTRA_ARGS += --trace --trace-structs

include $(shell cocotb-config --makefiles)/Makefile.sim