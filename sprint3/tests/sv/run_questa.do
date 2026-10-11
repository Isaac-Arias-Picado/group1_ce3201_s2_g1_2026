# run_questa.do - Sprint 3
onerror {quit -f -code 1}

quit -sim

if {[file exists work]} {
    vdel -all
}
vlib work

# RTL del Sprint 3
vlog -sv ../../src/bus_arbiter.sv

# Testbenches
vlog -sv tb_bus_arbiter.sv

# TB 1: bus_arbiter
vsim -onfinish stop -voptargs="+acc -suppress 10908" -wlf bus_arbiter.wlf work.tb_bus_arbiter
log -r /*
run -all
quit -sim

quit -f