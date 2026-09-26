.PHONY: simulate_questa view_questa clean

simulate_questa:
	vsim -c -do run_questa.do -l transcript.log
	python3 parse_logs.py transcript.log

view_questa:
	vsim -view top_level.wlf -do wave_top_level.do

clean:
	rm -f transcript.log questa_test_summary.log *.wlf
	rm -rf work
