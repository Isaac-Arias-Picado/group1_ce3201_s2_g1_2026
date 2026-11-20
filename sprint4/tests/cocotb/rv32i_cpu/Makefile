SIM ?= verilator
TOPLEVEL_LANG ?= verilog

# 1. Paquetes (SIEMPRE primero)
VERILOG_SOURCES += $(PWD)/../../../src/alu_types_pkg.sv
VERILOG_SOURCES += $(PWD)/../../../src/cpu_pkg.sv

# 2. Módulos reutilizados del Sprint 3
VERILOG_SOURCES += $(PWD)/../../../../sprint3/src/register_nb.sv
VERILOG_SOURCES += $(PWD)/../../../src/regfile_32.sv

# 3. Módulos del Sprint 4
VERILOG_SOURCES += $(PWD)/../../../src/alu.sv
VERILOG_SOURCES += $(PWD)/../../../src/control_unit.sv
VERILOG_SOURCES += $(PWD)/../../../src/datapath.sv
VERILOG_SOURCES += $(PWD)/../../../src/rv32i_cpu.sv

TOPLEVEL = rv32i_cpu
COCOTB_TEST_MODULES = test_rv32i_cpu

include $(shell cocotb-config --makefiles)/Makefile.sim