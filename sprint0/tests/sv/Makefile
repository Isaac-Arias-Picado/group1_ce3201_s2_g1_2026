TB_NAME ?= tb_parity_checker

SRC_FILES += ../../src/parity_checker_behavioral.sv
SRC_FILES += ../../src/parity_checker_structural.sv

LOG_FILE = transcript.log

.PHONY: simulate_questa clean parse all run

simulate_questa:
	vlib work
	vlog -sv $(SRC_FILES) $(TB_NAME).sv -l $(LOG_FILE)
	vsim -c -do "run -all; quit" work.$(TB_NAME) -l $(LOG_FILE) -appendlog

parse:
	@echo "=================================================="
	@echo "Ejecutando parser de logs..."
	@echo "=================================================="
	python3 parse_logs.py $(LOG_FILE)
	@echo ""
	@cat questa_test_summary.log

all: simulate_questa parse

run: all

clean:
	rm -rf work
	rm -f $(LOG_FILE)
	rm -f vsim.wlf
	rm -f questa_test_summary.log