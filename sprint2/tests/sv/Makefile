SPRINT1_SRC_DIR := ../../../sprint1/src
SRC_DIR := ../../src
TB := tb_register_bank.sv

# alu.sv, alu_types_pkg.sv, bin_to_bcd.sv y seg7_decoder.sv NO se copian a
# sprint2/src: se reutilizan directamente desde sprint1 (instrucciones del
# sprint: se reutilizan los componentes ya construidos, no se duplican).
SOURCES := $(SPRINT1_SRC_DIR)/alu_types_pkg.sv \
           $(SPRINT1_SRC_DIR)/alu.sv \
           $(SPRINT1_SRC_DIR)/bin_to_bcd.sv \
           $(SPRINT1_SRC_DIR)/seg7_decoder.sv \
           $(SRC_DIR)/register_16b.sv \
           $(SRC_DIR)/register_bank.sv \
           $(SRC_DIR)/sync_double_flop.sv \
           $(SRC_DIR)/edge_detector.sv \
           $(SRC_DIR)/reset_bridge.sv \
           $(SRC_DIR)/top_level.sv \
           $(TB)

.PHONY: simulate_icarus simulate_questa clean

# Herramienta requerida por las instrucciones del sprint. Corre Questa en
# modo batch con run_questa.do (compila, configura .wlf, ejecuta), y
# parse_logs.py procesa el transcript real para generar el resumen.
simulate_questa:
	vsim -c -do run_questa.do -l transcript.log
	python3 parse_logs.py transcript.log

# Verificacion adicional open-source para CI (job open-source-verification
# del Gatekeeper). No sustituye a simulate_questa: Questa sigue siendo la
# herramienta exigida por las instrucciones del sprint.
simulate_icarus:
	iverilog -g2012 -o sim_out $(SOURCES)
	vvp sim_out | tee transcript.log
	python3 parse_logs.py transcript.log

clean:
	rm -f sim_out transcript.log questa_test_summary.log *.wlf
	rm -rf work
