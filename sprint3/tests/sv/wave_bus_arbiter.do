configure wave -signalnamewidth 1
add wave -divider "vJTAG"
add wave -radix hex      /tb_bus_arbiter/vjtag_addr
add wave -radix hex      /tb_bus_arbiter/vjtag_wdata
add wave                 /tb_bus_arbiter/vjtag_valid
add wave                 /tb_bus_arbiter/vjtag_ready
add wave -divider "FSM"
add wave -radix hex      /tb_bus_arbiter/fsm_addr
add wave                 /tb_bus_arbiter/fsm_valid
add wave                 /tb_bus_arbiter/fsm_ready
add wave                 /tb_bus_arbiter/fsm_block
add wave -divider "Bus"
add wave -radix hex      /tb_bus_arbiter/bus_addr
add wave                 /tb_bus_arbiter/bus_valid
add wave                 /tb_bus_arbiter/bus_ready
add wave -divider "Interno"
add wave                 /tb_bus_arbiter/dut/grant_vjtag
add wave                 /tb_bus_arbiter/dut/grant_fsm
add wave                 /tb_bus_arbiter/dut/fsm_locked
wave zoom full