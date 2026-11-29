SIM ?= verilator
TOPLEVEL_LANG ?= verilog

SPRINT4_ROOT := $(CURDIR)/../../..
SPRINT2_ROOT := $(SPRINT4_ROOT)/../sprint2
SPRINT1_ROOT := $(SPRINT4_ROOT)/../sprint1
SPRINT3_ROOT := $(SPRINT4_ROOT)/../sprint3

VERILOG_SOURCES = \
    $(SPRINT4_ROOT)/src/bus_pkg.sv \
    $(SPRINT1_ROOT)/src/alu_types_pkg.sv \
    $(SPRINT4_ROOT)/src/cpu_pkg.sv \
    $(SPRINT3_ROOT)/src/register_nb.sv \
    $(SPRINT3_ROOT)/src/regfile_32.sv \
    $(SPRINT1_ROOT)/src/alu.sv \
    $(SPRINT4_ROOT)/src/alu_rv32i.sv \
    $(SPRINT4_ROOT)/src/control_unit.sv \
    $(SPRINT4_ROOT)/src/datapath.sv \
    $(SPRINT4_ROOT)/src/rv32i_cpu.sv \
    $(SPRINT4_ROOT)/src/bus_arbiter.sv \
    $(SPRINT4_ROOT)/src/mmio_router.sv \
    $(SPRINT4_ROOT)/src/ram_m10k.sv \
    $(SPRINT3_ROOT)/src/control_regs.sv \
    $(SPRINT4_ROOT)/src/control_regs_rv32i.sv \
    $(SPRINT4_ROOT)/src/cpu_step_adapter.sv \
    $(SPRINT4_ROOT)/src/system_top.sv \
    $(SPRINT2_ROOT)/src/sync_double_flop.sv \
    $(SPRINT2_ROOT)/src/edge_detector.sv \
    $(SPRINT4_ROOT)/src/step_clock.sv \
    $(CURDIR)/altclkctrl_model.sv \
    $(CURDIR)/tb_step.sv

COMPILE_ARGS += -I$(SPRINT4_ROOT)/src -I$(SPRINT3_ROOT)/src
EXTRA_ARGS   += --timing -Wno-fatal -Wno-lint -Wno-UNUSEDSIGNAL \
                -Wno-PINCONNECTEMPTY -Wno-IMPORTSTAR -Wno-UNDRIVEN \
                -Wno-EOFNEWLINE -Wno-WIDTHEXPAND -Wno-DECLFILENAME \
                -Wno-VARHIDDEN -Wno-CASEINCOMPLETE -Wno-TIMESCALEMOD \
                --public-flat-rw

TOPLEVEL := tb_step
COCOTB_TEST_MODULES := test_step_clock

.DEFAULT_GOAL := sim

IMG_HEX := $(CURDIR)/../e2e/img_reduced.hex

$(IMG_HEX): $(CURDIR)/../e2e/img_gen.py
	cd $(CURDIR)/../e2e && python3 img_gen.py

sim: $(IMG_HEX)

include $(shell cocotb-config --makefiles)/Makefile.sim
