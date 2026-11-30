SIM ?= verilator
TOPLEVEL_LANG ?= verilog

# El paquete SIEMPRE debe ir primero
VERILOG_SOURCES += $(CURDIR)/../../../../sprint1/src/alu_types_pkg.sv
VERILOG_SOURCES += $(CURDIR)/../../../src/cpu_pkg.sv
VERILOG_SOURCES += $(CURDIR)/../../../../sprint1/src/alu.sv
VERILOG_SOURCES += $(CURDIR)/../../../src/alu_rv32i.sv

TOPLEVEL = alu_rv32i
COCOTB_TEST_MODULES = test_alu

COMPILE_ARGS += -GWIDTH=32

include $(shell cocotb-config --makefiles)/Makefile.sim