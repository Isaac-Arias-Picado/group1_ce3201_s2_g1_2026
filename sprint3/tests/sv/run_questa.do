# run_questa.do - Sprint 3
onerror {quit -f -code 1}

quit -sim

if {[file exists work]} {
    vdel -all
}
vlib work

# ==========================================
# Sprint 1 (Dependencias de la ALU)
# ==========================================
vlog -sv ../../../sprint1/src/alu_types_pkg.sv
vlog -sv ../../../sprint1/src/alu.sv

# ==========================================
# Sprint 3 (RTL propio)
# ==========================================
vlog -sv ../../src/bus_arbiter.sv
vlog -sv ../../src/ram_128kb.sv
vlog -sv ../../src/register_nb.sv
vlog -sv ../../src/regfile_32.sv
vlog -sv ../../src/hw_timer.sv
vlog -sv ../../src/mmio_router.sv
vlog -sv ../../src/control_regs.sv
vlog -sv ../../src/custom_logic.sv
vlog -sv ../../src/led_hex_driver.sv
vlog -sv ../../src/vjtag_bus_bridge.sv

# ==========================================
# Bloques base (del profesor)
# ==========================================
vlog -sv ../../blocks/bcd2seven/bcd2seven_seg_pkg.sv
vlog -sv ../../blocks/bcd2seven/bcd2seven_seg_decoder.sv
vlog -sv ../../blocks/vjtag_interface/vjtag_interface.sv

# ==========================================
# Top Level (con macro para simulación)
# ==========================================
vlog -sv +define+SIMULATION ../../src/top_level.sv

# ==========================================
# Testbenches
# ==========================================
vlog -sv tb_bus_arbiter.sv
vlog -sv tb_hw_timer.sv
vlog -sv tb_custom_logic.sv
vlog -sv tb_top_level.sv
vlog -sv tb_vjtag_bus_bridge.sv
vlog -sv tb_top_level_16k.sv

# ==========================================
# Simulaciones
# ==========================================

# TB 1: bus_arbiter
vsim -onfinish stop -voptargs="+acc -suppress 10908" -wlf bus_arbiter.wlf work.tb_bus_arbiter
log -r /*
run -all
quit -sim

# TB 2: hw_timer
vsim -onfinish stop -voptargs="+acc -suppress 10908" -wlf hw_timer.wlf work.tb_hw_timer
log -r /*
run -all
quit -sim

# TB 3: custom_logic
vsim -onfinish stop -voptargs="+acc -suppress 10908" -wlf custom_logic.wlf work.tb_custom_logic
log -r /*
run -all
quit -sim

# TB 4: Integración (Top Level Completo)
# No guardamos todo el log (/*) para evitar que sea lento
vsim -onfinish stop -voptargs="+acc -suppress 10908" -wlf top_level.wlf work.tb_top_level
run -all
quit -sim

# TB 5: vjtag_bus_bridge (handshake CDC, overrun, lectura)
vsim -onfinish stop -voptargs="+acc -suppress 10908" -wlf vjtag_bus_bridge.wlf work.tb_vjtag_bus_bridge
log -r /*
run -all
quit -sim

# TB 6: Integración completa (16384 píxeles, done de STATUS, binarización completa)
vsim -onfinish stop -voptargs="+acc -suppress 10908" -wlf top_level_16k.wlf work.tb_top_level_16k
run -all
quit -sim

quit -f
