
SRC_DIR := ../../src
TB := tb_x_propagation.sv
SOURCES := $(SRC_DIR)/alu_types_pkg.sv $(SRC_DIR)/alu.sv $(SRC_DIR)/ctrl_decoder.sv $(TB)
 
.PHONY: simulate_icarus clean
 
simulate_icarus:
	iverilog -g2012 -o sim_out $(SOURCES)
	vvp sim_out | tee transcript.log
	@grep -q "ALL_TESTS_PASSED" transcript.log || (echo "ERROR: ALL_TESTS_PASSED marker not found - alguna prueba fallo" && exit 1)
 
clean:
	rm -f sim_out transcript.log
