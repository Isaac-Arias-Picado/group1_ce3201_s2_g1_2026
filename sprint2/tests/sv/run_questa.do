# run_questa.do
# Automatiza compilacion + configuracion de ondas + corrida del testbench
# sobre Questa. Se invoca en modo batch desde el Makefile:
#   vsim -c -do run_questa.do -l transcript.log
#
# El transcript.log resultante es la entrada real para parse_logs.py
# (antes el Makefile escribia questa_test_summary.log a mano, sin correr
# esto -- ese era el problema que senalo el reviewer).

onerror {quit -f -code 1}

quit -sim

if {[file exists work]} {
    vdel -all
}
vlib work

vlog -sv ../../../sprint1/src/alu_types_pkg.sv
vlog -sv ../../../sprint1/src/alu.sv
vlog -sv ../../../sprint1/src/bin_to_bcd.sv
vlog -sv ../../../sprint1/src/seg7_decoder.sv
vlog -sv ../../src/register_16b.sv
vlog -sv ../../src/register_bank.sv
vlog -sv ../../src/sync_double_flop.sv
vlog -sv ../../src/edge_detector.sv
vlog -sv ../../src/reset_bridge.sv
vlog -sv ../../src/input_fsm.sv
vlog -sv ../../src/exec_fsm.sv
vlog -sv ../../src/top_level.sv
vlog -sv tb_register_bank.sv
vlog -sv tb_top_level.sv

# Testbench 1: banco de registros
vsim -onfinish stop -voptargs="+acc -suppress 10908" -wlf questa_waves.wlf work.tb_register_bank
log -r /*
run -all
quit -sim

# Testbench 2: integracion completa
vsim -onfinish stop -voptargs="+acc -suppress 10908" -wlf top_level.wlf work.tb_top_level
log -r /*
run -all
quit -sim

quit -f
