.PHONY: simulate_questa view_system_top simulate_rv32i_prof view_rv32i_prof clean

simulate_questa:
	vsim -c -do run_questa.do -l transcript.log
	python3 parse_logs.py transcript.log

view_system_top:
	vsim -view system_top.wlf -do wave_system_top.do

# Testbench del docente sobre rv32i_cpu con traza VCD (Verilator), convertida a WLF.
simulate_rv32i_prof:
	$(MAKE) -C ../cocotb rv32i_prof VERILATOR_TRACE=1
	vcd2wlf ../rv32i_prof/dump.vcd rv32i_prof.wlf

view_rv32i_prof:
	vsim -view rv32i_prof.wlf -do wave_rv32i_cpu.do

clean:
	rm -f transcript.log *.wlf
	rm -rf work
