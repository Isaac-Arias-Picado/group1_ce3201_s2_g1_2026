SIM ?= verilator
TOPLEVEL_LANG ?= verilog

SPRINT1_SRC := ../../../../sprint1/src
SPRINT2_SRC := ../../../src

VERILOG_SOURCES += $(SPRINT1_SRC)/alu_types_pkg.sv
VERILOG_SOURCES += $(SPRINT1_SRC)/alu.sv
VERILOG_SOURCES += $(SPRINT1_SRC)/bin_to_bcd.sv
VERILOG_SOURCES += $(SPRINT1_SRC)/seg7_decoder.sv
VERILOG_SOURCES += $(SPRINT2_SRC)/register_16b.sv
VERILOG_SOURCES += $(SPRINT2_SRC)/register_bank.sv
VERILOG_SOURCES += $(SPRINT2_SRC)/sync_double_flop.sv
VERILOG_SOURCES += $(SPRINT2_SRC)/edge_detector.sv
VERILOG_SOURCES += $(SPRINT2_SRC)/reset_bridge.sv
VERILOG_SOURCES += $(SPRINT2_SRC)/input_fsm.sv
VERILOG_SOURCES += $(SPRINT2_SRC)/exec_fsm.sv
VERILOG_SOURCES += $(SPRINT2_SRC)/top_level.sv

TOPLEVEL := top_level
MODULE := test_top_level

EXTRA_ARGS += --trace --trace-structs

include $(shell cocotb-config --makefiles)/Makefile.sim