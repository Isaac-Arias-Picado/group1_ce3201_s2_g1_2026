# run_questa.do - Sprint 4 (proyecto final)
# Uso (desde sprint4/tests/sv):  vsim -c -do run_questa.do -l transcript.log
onerror {quit -f -code 1}

quit -sim

if {[file exists work]} {
    vdel -all
}
vlib work

# -svinputport=var: los puertos de entrada con tipo definido por el usuario
# (struct/enum de cpu_pkg) son variables, como define IEEE 1800 para tipos no net.
set VLOG_OPTS "-sv -svinputport=var"

# ==========================================
# Paquetes
# ==========================================
eval vlog $VLOG_OPTS ../../src/bus_pkg.sv
eval vlog $VLOG_OPTS ../../../sprint1/src/alu_types_pkg.sv
eval vlog $VLOG_OPTS ../../src/cpu_pkg.sv

# ==========================================
# CPU RV32I (register_nb y regfile_32 se reutilizan del Sprint 3)
# ==========================================
eval vlog $VLOG_OPTS ../../../sprint3/src/register_nb.sv
eval vlog $VLOG_OPTS ../../../sprint3/src/regfile_32.sv
eval vlog $VLOG_OPTS ../../../sprint1/src/alu.sv
eval vlog $VLOG_OPTS ../../src/alu_rv32i.sv
eval vlog $VLOG_OPTS ../../src/control_unit.sv
eval vlog $VLOG_OPTS ../../src/datapath.sv
eval vlog $VLOG_OPTS ../../src/rv32i_cpu.sv

# ==========================================
# Sistema: bus, memorias y registros
# ==========================================
eval vlog $VLOG_OPTS ../../src/bus_arbiter.sv
eval vlog $VLOG_OPTS ../../src/mmio_router.sv
eval vlog $VLOG_OPTS ../../src/ram_m10k.sv
eval vlog $VLOG_OPTS ../../../sprint3/src/control_regs.sv
eval vlog $VLOG_OPTS ../../src/control_regs_rv32i.sv
eval vlog $VLOG_OPTS ../../src/cpu_step_adapter.sv
eval vlog $VLOG_OPTS ../../src/system_top.sv

# ==========================================
# Testbenches
# ==========================================
eval vlog $VLOG_OPTS tb_system_top.sv

# ==========================================
# TB 1: sistema completo con firmware
# ==========================================
vsim -onfinish stop -voptargs="+acc -suppress 10908" -wlf system_top.wlf work.tb_system_top
log /tb_system_top/*
log -r /tb_system_top/dut/u_cpu/*
log /tb_system_top/dut/u_arb/*
run -all
quit -sim

quit -f
