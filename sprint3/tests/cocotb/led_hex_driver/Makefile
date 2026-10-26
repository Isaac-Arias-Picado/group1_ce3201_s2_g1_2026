SIM ?= verilator
TOPLEVEL_LANG ?= verilog

VERILOG_SOURCES += $(CURDIR)/../../../src/led_hex_driver.sv

TOPLEVEL := led_hex_driver
COCOTB_TEST_MODULES := test_led_hex_driver

EXTRA_ARGS += --trace --trace-structs

include $(shell cocotb-config --makefiles)/Makefile.sim