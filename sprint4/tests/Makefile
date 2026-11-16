# =============================================================================
# Runner de tests de sprint4 — delega a cocotb/
# Uso:
#   make            → corre todos los tests cocotb (alu, bus_arbiter, ..., e2e)
#   make e2e        → corre solo el E2E
#   make rv32i_prof → corre solo el testbench del docente sobre nuestro CPU
#   make clean
# =============================================================================

.PHONY: all cocotb e2e rv32i_prof clean

all: cocotb

cocotb:
	$(MAKE) -C cocotb

e2e:
	$(MAKE) -C cocotb e2e

rv32i_prof:
	$(MAKE) -C cocotb rv32i_prof

clean:
	$(MAKE) -C cocotb clean