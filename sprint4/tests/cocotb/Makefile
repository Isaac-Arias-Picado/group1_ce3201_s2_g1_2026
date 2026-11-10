.PHONY: all alu bus_arbiter control_unit mmio_router ram_m10k rv32i_cpu e2e clean

all: alu bus_arbiter control_unit mmio_router ram_m10k rv32i_cpu e2e

alu:
	$(MAKE) -C alu

bus_arbiter:
	$(MAKE) -C bus_arbiter

control_unit:
	$(MAKE) -C control_unit

mmio_router:
	$(MAKE) -C mmio_router

ram_m10k:
	$(MAKE) -C ram_m10k

rv32i_cpu:
	$(MAKE) -C rv32i_cpu

e2e:
	$(MAKE) -C e2e

clean:
	@for d in alu bus_arbiter control_unit mmio_router ram_m10k rv32i_cpu e2e; do \
	    $(MAKE) -C $$d clean; \
	done