# Formas de onda del testbench del docente (29 pruebas: 28 instrucciones y decodificacion ilegal) sobre rv32i_cpu.
# Uso (desde sprint4/tests/sv): make view_rv32i_prof
# La traza se genera con: make -C ../cocotb rv32i_prof VERILATOR_TRACE=1
onerror {resume}
quietly WaveActivateNextPane {} 0

# Nombres de los estados de la FSM (orden de state_t en cpu_pkg)
radix define estado_fsm {
    4'd0  "FETCH"     -color "Gold",
    4'd1  "DECODE"    -color "Cyan",
    4'd2  "MEM_ADR"   -color "Orange",
    4'd3  "MEM_READ"  -color "Orange",
    4'd4  "MEM_WB"    -color "Orange",
    4'd5  "MEM_WRITE" -color "Orange",
    4'd6  "EXECUTE"   -color "Green",
    4'd7  "ALU_WB"    -color "Green",
    4'd8  "BRANCH"    -color "Magenta",
    4'd9  "JUMP"      -color "Magenta",
    4'd10 "LUI"       -color "Green",
    -default hexadecimal
}

# Opcodes de las 8 familias de instrucciones (cpu_pkg)
radix define opcode_rv32i {
    7'b0000011 "LOAD",
    7'b0100011 "STORE",
    7'b0110011 "OP",
    7'b0010011 "OP_IMM",
    7'b1100011 "BRANCH",
    7'b1101111 "JAL",
    7'b1100111 "JALR",
    7'b0110111 "LUI",
    -default binary
}

add wave -noupdate -divider {Reloj y reset}
add wave -noupdate -color White /clk
add wave -noupdate -color Red /reset

add wave -noupdate -divider {FSM e instruccion}
add wave -noupdate -color Gold -radix estado_fsm -label estado /rv32i_cpu/u_cu/current_state
add wave -noupdate -color Cyan -radix hexadecimal -label PC /rv32i_cpu/u_datapath/pc_reg
add wave -noupdate -color Cyan -radix hexadecimal -label IR /rv32i_cpu/u_datapath/ir_reg
add wave -noupdate -color Cyan -radix opcode_rv32i -label opcode /rv32i_cpu/opcode
add wave -noupdate -color Red -label ilegal /rv32i_cpu/illegal_instruction

add wave -noupdate -divider {Bus de instrucciones}
add wave -noupdate -color Green /imem_valid
add wave -noupdate -color Green /imem_ready
add wave -noupdate -color Green -radix hexadecimal /imem_addr
add wave -noupdate -color Green -radix hexadecimal /imem_rdata

add wave -noupdate -divider {Bus de datos}
add wave -noupdate -color Orange /dmem_valid
add wave -noupdate -color Orange /dmem_ready
add wave -noupdate -color Orange /dmem_we
add wave -noupdate -color Orange -radix hexadecimal /dmem_addr
add wave -noupdate -color Orange -radix hexadecimal /dmem_wdata
add wave -noupdate -color Orange -radix hexadecimal /dmem_rdata

add wave -noupdate -divider {ALU}
add wave -noupdate -color Magenta -radix hexadecimal -label A /rv32i_cpu/u_datapath/u_alu/src_a
add wave -noupdate -color Magenta -radix hexadecimal -label B /rv32i_cpu/u_datapath/u_alu/src_b
add wave -noupdate -color Magenta -radix hexadecimal -label resultado /rv32i_cpu/u_datapath/u_alu/result
add wave -noupdate -color Magenta -label Zero /rv32i_cpu/u_datapath/zero
add wave -noupdate -color Magenta -label salto_tomado /rv32i_cpu/u_datapath/branch_taken

TreeUpdate [SetDefaultTree]
configure wave -timelineunits ns
configure wave -namecolwidth 190
configure wave -valuecolwidth 90

# Cursores 5 ns despues del fin del primer reset y de la primera instruccion (PC 0x0 -> 0x4)
wave cursor add -time 30ns
wave cursor add -time 100ns

update
wave zoom range 0ns 300ns
