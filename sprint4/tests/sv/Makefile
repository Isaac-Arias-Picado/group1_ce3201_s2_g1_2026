.PHONY: simulate_questa view_system_top clean

simulate_questa:
	vsim -c -do run_questa.do -l transcript.log
	python3 parse_logs.py transcript.log

view_system_top:
	vsim -view system_top.wlf -do wave_system_top.do

clean:
	rm -f transcript.log *.wlf
	rm -rf work
