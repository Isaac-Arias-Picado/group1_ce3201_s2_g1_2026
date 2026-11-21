# Formas de onda del TB de sistema (tb_system_top). Uso: make view_system_top
# Colores por grupo: reloj y control (blanco/rojo), CPU (dorado), bus de
# instrucciones (verde), bus de datos (naranja), arbitro y host (cian).
# Cursores, en orden: fin del reset, start de la corrida 1, done de la corrida 1,
# start de la corrida 2 (con stalls) y done de la corrida 2.
onerror {resume}
quietly WaveActivateNextPane {} 0

add wave -noupdate -divider {Reloj y control}
add wave -noupdate -color White /tb_system_top/clk
add wave -noupdate -color Red /tb_system_top/rst_n
add wave -noupdate -color Yellow -label busy /tb_system_top/busy_flag
add wave -noupdate -color Yellow -label done /tb_system_top/done_flag
add wave -noupdate -color Red -label stall_inject /tb_system_top/stall_inject

add wave -noupdate -divider {CPU}
add wave -noupdate -color Gold -label estado /tb_system_top/dut/u_cpu/current_state
add wave -noupdate -color Gold -radix hexadecimal -label PC /tb_system_top/dut/u_cpu/u_datapath/pc_reg
add wave -noupdate -color Gold -radix hexadecimal -label IR /tb_system_top/dut/u_cpu/u_datapath/ir_reg

add wave -noupdate -divider {Bus de instrucciones}
add wave -noupdate -color Green /tb_system_top/dut/u_cpu/imem_valid
add wave -noupdate -color Green /tb_system_top/dut/u_cpu/imem_ready
add wave -noupdate -color Green -radix hexadecimal /tb_system_top/dut/u_cpu/imem_addr

add wave -noupdate -divider {Bus de datos}
add wave -noupdate -color Orange /tb_system_top/dut/u_cpu/dmem_valid
add wave -noupdate -color Orange /tb_system_top/dut/u_cpu/dmem_ready
add wave -noupdate -color Orange /tb_system_top/dut/u_cpu/dmem_we
add wave -noupdate -color Orange -radix hexadecimal /tb_system_top/dut/u_cpu/dmem_addr
add wave -noupdate -color Orange -radix hexadecimal /tb_system_top/dut/u_cpu/dmem_wdata

add wave -noupdate -divider {Arbitro y host}
add wave -noupdate -color Cyan -label manager_activo /tb_system_top/dut/u_arb/bus_mgr_id
add wave -noupdate -color Cyan -label lock /tb_system_top/dut/u_arb/locked
add wave -noupdate -color Cyan /tb_system_top/vjtag_valid
add wave -noupdate -color Cyan /tb_system_top/vjtag_ready

TreeUpdate [SetDefaultTree]
configure wave -timelineunits ns
configure wave -namecolwidth 190
configure wave -valuecolwidth 90

wave cursor add -time 90ns
wave cursor add -time 10830ns
wave cursor add -time 675370ns
wave cursor add -time 706290ns
wave cursor add -time 1523930ns

update
wave zoom full
