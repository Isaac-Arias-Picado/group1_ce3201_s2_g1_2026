SIM ?= verilator
TOPLEVEL_LANG ?= verilog

# Compilar el paquete primero
VERILOG_SOURCES += $(CURDIR)/../../../../sprint1/src/alu_types_pkg.sv 
VERILOG_SOURCES += $(CURDIR)/../../../src/cpu_pkg.sv
VERILOG_SOURCES += $(CURDIR)/../../../src/control_unit.sv

TOPLEVEL = control_unit
COCOTB_TEST_MODULES = test_control_unit

include $(shell cocotb-config --makefiles)/Makefile.sim