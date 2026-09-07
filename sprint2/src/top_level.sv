module top_level
    import alu_types_pkg::*;
(
    input  logic [9:0] SW,
    input  logic [3:0] KEY,
    
    output logic [6:0] HEX0,
    output logic [6:0] HEX1,
    output logic [6:0] HEX2,
    output logic [6:0] HEX3,
    output logic [6:0] HEX4,
    output logic [6:0] HEX5,
    output logic [9:0] LEDR
);
    // Decodificacion de registros desde SW
    logic [1:0]  rd;
    logic [1:0]  rs1;
    logic [1:0]  rs2;
    alu_op_t opcode;
    
    // Banco de Registros
    logic [15:0] read_data1;
    logic [15:0] read_data2;
    logic        write_enable;
    logic [15:0] write_data;
    
    // ALU
    logic [15:0] alu_result;
    flags_t      alu_flags;
    
    always_comb begin
        // Valores por defecto
        rd     = 2'b00;
        rs1    = 2'b00;
        rs2    = 2'b00;
        opcode = ADD;
        
        // NOTA: write_enable y write_data vienen de la FSM de Ejecucion
        // (se implementaran en US 3.2)
        write_enable = 1'b0;
        write_data   = 16'h0000;
        
        unique case (SW[7:6])
            2'b01: begin
                rd  = SW[5:4];
                rs1 = SW[3:2];
                rs2 = SW[1:0];
            end
            
            2'b10: begin
                unique case (SW[2:0])
                  3'b000: opcode = ADD;
                  3'b001: opcode = SUB;
                  3'b010: opcode = AND;
                  3'b011: opcode = OR;
                  3'b100: opcode = XOR;
                  3'b101: opcode = SLL;
                  3'b110: opcode = SRL;
                  3'b111: opcode = SRA;
                default: opcode = ADD;
               endcase
            end
            
            default: begin
                
            end
        endcase
    end
    
    register_bank u_register_bank (
        .clk          (CLOCK_50),
        .rst_n        (KEY[0]),  // Reset asincronico (activo bajo)
        .write_enable (write_enable),
        .rd           (rd),
        .rs1          (rs1),
        .rs2          (rs2),
        .write_data   (write_data),
        .read_data1   (read_data1),
        .read_data2   (read_data2)
    );

    
    alu #(
        .WIDTH(16)
    ) u_alu (
        .src_a  (read_data1),
        .src_b  (read_data2),
        .op     (opcode),
        .result (alu_result),
        .flags  (alu_flags)
    );


    assign LEDR[7]    = alu_flags.Negative;     // Negative
    assign LEDR[6]    = alu_flags.Zero;     // Zero
    assign LEDR[5]    = alu_flags.Carry;     // Carry
    assign LEDR[4]    = alu_flags.Overflow;     // Overflow
    
    // (Opcional: muestra parte de read_data1 en LEDR[3:0])
    assign LEDR[3:0]  = read_data1[3:0];
    
    // Los demás LEDs se dejan en 0
    assign LEDR[9:8]  = 2'b00;
	 
   // Por ahora, muestra el resultado de la ALU en los displays
   // (Esto se completará en US 4.1 con la conversion a decimal)
   // NOTA: Esta seccion es temporal para verificar el banco de registros
    
    logic [23:0] bcd_digits;
    
    bin_to_bcd #(
        .WIDTH(16),
        .NUM_DIGITS(6)
    ) u_bcd_display (
        .bin_in  (alu_result),
        .bcd_out (bcd_digits)
    );
    
    seg7_decoder u_seg7_0 (
        .bcd_digit  (bcd_digits[3:0]),
        .seg_out (HEX0)
    );
    
    seg7_decoder u_seg7_1 (
        .bcd_digit  (bcd_digits[7:4]),
        .seg_out (HEX1)
    );
    
    seg7_decoder u_seg7_2 (
        .bcd_digit  (bcd_digits[11:8]),
        .seg_out (HEX2)
    );
    
    seg7_decoder u_seg7_3 (
        .bcd_digit  (bcd_digits[15:12]),
        .seg_out (HEX3)
    );
    
    seg7_decoder u_seg7_4 (
        .bcd_digit  (bcd_digits[19:16]),
        .seg_out (HEX4)
    );
    
    seg7_decoder u_seg7_5 (
        .bcd_digit  (bcd_digits[23:20]),
        .seg_out (HEX5)
    );

endmodule
