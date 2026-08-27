// ============================================================================
// top_level.sv - Versión Mínima para Desbloquear CI
// 
// Descripción: Módulo top-level placeholder para que Quartus compile
//              y el gatekeeper del CI pase
// ============================================================================

import alu_types_pkg::*;

module top_level (
  // Entradas físicas 
  input  logic [9:0] SW,
  input  logic [3:0] KEY,
  input  logic       CLOCK_50,
  
  // Salidas físicas
  output logic [6:0] HEX0,
  output logic [6:0] HEX1,
  output logic [6:0] HEX2,
  output logic [6:0] HEX3,
  output logic [6:0] HEX4,
  output logic [6:0] HEX5,
  output logic [9:0] LEDR
);

  alu_op_t   current_op;
  flags_t    status_flags;
  
  always_comb begin
    // Mapear SW[9:7] a opcode 
    case (SW[9:7])
      3'b000: current_op = ADD;
      3'b001: current_op = SUB;
      3'b010: current_op = AND;
      3'b011: current_op = OR;
      3'b100: current_op = XOR;
      3'b101: current_op = SLL;
      3'b110: current_op = SRL;
      3'b111: current_op = SRA;
      default: current_op = ADD;
    endcase
    
    // Flags en cero 
    status_flags = 4'b0000;
    
    // Mostrar opcode en LEDs
    LEDR[9:7] = current_op;
    LEDR[6:0] = 7'b0000000;
    
    // Displays apagados 
    HEX0 = 7'b1111111;
    HEX1 = 7'b1111111;
    HEX2 = 7'b1111111;
    HEX3 = 7'b1111111;
    HEX4 = 7'b1111111;
    HEX5 = 7'b1111111;
  end

endmodule : top_level