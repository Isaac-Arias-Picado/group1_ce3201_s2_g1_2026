# Formas de onda del TB de sistema. Uso: make view_system_top
onerror {resume}
quietly WaveActivateNextPane {} 0

add wave -noupdate -divider {Reloj y control}
add wave -noupdate /tb_system_top/clk
add wave -noupdate /tb_system_top/rst_n
add wave -noupdate /tb_system_top/busy_flag
add wave -noupdate /tb_system_top/done_flag
add wave -noupdate /tb_system_top/stall_inject

add wave -noupdate -divider {CPU}
add wave -noupdate /tb_system_top/dut/u_cpu/current_state
add wave -noupdate -radix hexadecimal /tb_system_top/dut/u_cpu/u_datapath/pc_reg
add wave -noupdate -radix hexadecimal /tb_system_top/dut/u_cpu/u_datapath/ir_reg

add wave -noupdate -divider {Bus de instrucciones}
add wave -noupdate /tb_system_top/dut/u_cpu/imem_valid
add wave -noupdate /tb_system_top/dut/u_cpu/imem_ready
add wave -noupdate -radix hexadecimal /tb_system_top/dut/u_cpu/imem_addr

add wave -noupdate -divider {Bus de datos}
add wave -noupdate /tb_system_top/dut/u_cpu/dmem_valid
add wave -noupdate /tb_system_top/dut/u_cpu/dmem_ready
add wave -noupdate /tb_system_top/dut/u_cpu/dmem_we
add wave -noupdate -radix hexadecimal /tb_system_top/dut/u_cpu/dmem_addr
add wave -noupdate -radix hexadecimal /tb_system_top/dut/u_cpu/dmem_wdata

add wave -noupdate -divider {Arbitro}
add wave -noupdate /tb_system_top/dut/u_arb/bus_mgr_id
add wave -noupdate /tb_system_top/dut/u_arb/locked
add wave -noupdate /tb_system_top/vjtag_valid
add wave -noupdate /tb_system_top/vjtag_ready

TreeUpdate [SetDefaultTree]
configure wave -timelineunits ns
update
wave zoom full
