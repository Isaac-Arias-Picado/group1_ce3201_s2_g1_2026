.PHONY: all bus_arbiter ram_128kb register_nb regfile_32 hw_timer \
        mmio_router control_regs custom_logic led_hex_driver clean

all: bus_arbiter ram_128kb register_nb regfile_32 hw_timer \
     mmio_router control_regs custom_logic led_hex_driver

bus_arbiter:
	$(MAKE) -C bus_arbiter

ram_128kb:
	$(MAKE) -C ram_128kb

register_nb:
	$(MAKE) -C register_nb

regfile_32:
	$(MAKE) -C regfile_32

hw_timer:
	$(MAKE) -C hw_timer

mmio_router:
	$(MAKE) -C mmio_router

control_regs:
	$(MAKE) -C control_regs

custom_logic:
	$(MAKE) -C custom_logic

led_hex_driver:
	$(MAKE) -C led_hex_driver

clean:
	@for d in bus_arbiter ram_128kb register_nb regfile_32 hw_timer \
	          mmio_router control_regs custom_logic led_hex_driver; do \
	    $(MAKE) -C $$d clean; \
	done