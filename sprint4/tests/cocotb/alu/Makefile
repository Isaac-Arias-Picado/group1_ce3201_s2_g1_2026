SIM ?= icarus
TOPLEVEL_LANG ?= verilog

# El paquete SIEMPRE debe ir primero
VERILOG_SOURCES += $(PWD)/../../../src/alu_types_pkg.sv
VERILOG_SOURCES += $(PWD)/../../../src/alu.sv

TOPLEVEL = alu
COCOTB_TEST_MODULES = test_alu

COMPILE_ARGS += -Palu.WIDTH=32

include $(shell cocotb-config --makefiles)/Makefile.sim