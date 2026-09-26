configure wave -signalnamewidth 1
add wave -divider "Entradas"
add wave -radix binary /tb_top_level/SW
add wave -radix binary /tb_top_level/KEY

add wave -divider "Control capturado"
add wave -radix binary   /tb_top_level/dut/menu_sync
add wave -radix unsigned /tb_top_level/dut/rd
add wave -radix unsigned /tb_top_level/dut/rs1
add wave -radix unsigned /tb_top_level/dut/rs2
add wave                 /tb_top_level/dut/opcode

add wave -divider "FSM Ensamblaje"
add wave -radix unsigned /tb_top_level/dut/nibble_count
add wave -radix hex      /tb_top_level/dut/assembled_word
add wave                 /tb_top_level/dut/word_ready

add wave -divider "FSM Ejecucion"
add wave /tb_top_level/dut/u_exec_fsm/state
add wave /tb_top_level/dut/pulse_key1
add wave /tb_top_level/dut/exec_write_enable

add wave -divider "Banco de registros"
add wave -radix decimal /tb_top_level/dut/u_register_bank/x1_out
add wave -radix decimal /tb_top_level/dut/u_register_bank/x2_out
add wave -radix decimal /tb_top_level/dut/u_register_bank/x3_out

add wave -divider "ALU y display"
add wave -radix decimal  /tb_top_level/dut/alu_result
add wave -radix decimal  /tb_top_level/dut/display_value
add wave                 /tb_top_level/dut/sign_bit
add wave -radix unsigned /tb_top_level/dut/magnitude

wave zoom full