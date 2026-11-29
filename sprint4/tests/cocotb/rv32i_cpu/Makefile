SIM ?= verilator
TOPLEVEL_LANG ?= verilog

# 1. Paquetes (SIEMPRE primero)
VERILOG_SOURCES += $(CURDIR)/../../../../sprint1/src/alu_types_pkg.sv
VERILOG_SOURCES += $(CURDIR)/../../../src/cpu_pkg.sv

# 2. Módulos reutilizados del Sprint 3
VERILOG_SOURCES += $(CURDIR)/../../../../sprint3/src/register_nb.sv
VERILOG_SOURCES += $(CURDIR)/../../../../sprint3/src/regfile_32.sv

# 3. Módulos del Sprint 4
VERILOG_SOURCES += $(CURDIR)/../../../../sprint1/src/alu.sv
VERILOG_SOURCES += $(CURDIR)/../../../src/alu_rv32i.sv
VERILOG_SOURCES += $(CURDIR)/../../../src/control_unit.sv
VERILOG_SOURCES += $(CURDIR)/../../../src/datapath.sv
VERILOG_SOURCES += $(CURDIR)/../../../src/rv32i_cpu.sv

TOPLEVEL = rv32i_cpu
COCOTB_TEST_MODULES = test_rv32i_cpu

include $(shell cocotb-config --makefiles)/Makefile.sim