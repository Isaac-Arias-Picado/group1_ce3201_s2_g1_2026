.PHONY: simulate_questa view_bus_arbiter view_hw_timer view_custom_logic clean

simulate_questa:
	vsim -c -do run_questa.do -l transcript.log
	python3 parse_logs.py transcript.log

view_bus_arbiter:
	vsim -view bus_arbiter.wlf -do wave_bus_arbiter.do

view_hw_timer:
	vsim -view hw_timer.wlf -do wave_hw_timer.do

view_custom_logic:
	vsim -view custom_logic.wlf -do wave_custom_logic.do

clean:
	rm -f transcript.log questa_test_summary.log *.wlf
	rm -rf work