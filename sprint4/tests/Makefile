# =============================================================================
# Runner de tests de sprint4 — delega a cocotb/
# Uso:
#   make            → corre todos los tests cocotb (alu, bus_arbiter, ..., e2e)
#   make e2e        → corre solo el E2E
#   make clean
# =============================================================================

.PHONY: all cocotb e2e clean

all: cocotb

cocotb:
	$(MAKE) -C cocotb

e2e:
	$(MAKE) -C cocotb e2e

clean:
	$(MAKE) -C cocotb clean