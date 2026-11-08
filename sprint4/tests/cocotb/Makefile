.PHONY: all alu control_unit rv32i_cpu clean

all: alu control_unit rv32i_cpu

alu:
	$(MAKE) -C alu

control_unit:
	$(MAKE) -C control_unit

rv32i_cpu:
	$(MAKE) -C rv32i_cpu

clean:
	@for d in alu control_unit rv32i_cpu; do \
	    $(MAKE) -C $$d clean; \
	done