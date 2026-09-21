# run_questa.do
# Automatiza compilacion + configuracion de ondas + corrida del testbench
# sobre Questa. Se invoca en modo batch desde el Makefile:
#   vsim -c -do run_questa.do -l transcript.log
#
# El transcript.log resultante es la entrada real para parse_logs.py
# (antes el Makefile escribia questa_test_summary.log a mano, sin correr
# esto -- ese era el problema que senalo el reviewer).

quit -sim

if {[file exists work]} {
    vdel -all
}
vlib work

vlog -sv ../../../sprint1/src/alu_types_pkg.sv
vlog -sv ../../../sprint1/src/alu.sv
vlog -sv ../../src/register_16b.sv
vlog -sv ../../src/register_bank.sv
vlog -sv ../../src/sync_double_flop.sv
vlog -sv ../../src/edge_detector.sv
vlog -sv ../../src/reset_bridge.sv
vlog -sv ../../../sprint1/src/bin_to_bcd.sv
vlog -sv ../../../sprint1/src/seg7_decoder.sv
vlog -sv ../../src/top_level.sv
vlog -sv tb_register_bank.sv

vsim -wlf questa_waves.wlf work.tb_register_bank

# Todas las senales de la testbench top, en hexadecimal, agregadas de
# forma recursiva en vez de listar cada path a mano. ModelSim-Intel FPGA
# Starter Edition no trae vopt/-voptargs (esas son features de Questa/SE
# completo), asi que se simula sin optimizar -- por defecto en ASE eso
# significa visibilidad completa de todas las senales sin flags extra.
add wave -r -hex /tb_register_bank/*

log -r /*

run -all

quit -f
