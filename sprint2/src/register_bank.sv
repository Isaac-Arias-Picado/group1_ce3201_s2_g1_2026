module register_bank (
    input  logic        clk,
    input  logic        rst_n,
    input  logic        write_enable,
    input  logic [1:0]  rd,
    input  logic [1:0]  rs1,
    input  logic [1:0]  rs2,
    input  logic [15:0] write_data,
    output logic [15:0] read_data1,
    output logic [15:0] read_data2
);

    // Señales de salida de cada registro 
    logic [15:0] x0_out, x1_out, x2_out, x3_out;

    //REGISTRO x0: Cableado permanentemente a 0
    assign x0_out = 16'h0000;
	 
    //REGISTROS: Proposito general
    register_16b reg_x1 (
        .clk      (clk),
        .rst_n    (rst_n),
        .write_en (write_enable && (rd == 2'b01)),
        .data_in  (write_data),
        .data_out (x1_out)
    );

    register_16b reg_x2 (
        .clk      (clk),
        .rst_n    (rst_n),
        .write_en (write_enable && (rd == 2'b10)),
        .data_in  (write_data),
        .data_out (x2_out)
    );
    register_16b reg_x3 (
        .clk      (clk),
        .rst_n    (rst_n),
        .write_en (write_enable && (rd == 2'b11)),
        .data_in  (write_data),
        .data_out (x3_out)
    );

    //MULTIPLEXORES DE LECTURA
    always_comb begin
        // Valores por defecto (evitan latches)
        read_data1 = 16'h0000;
        read_data2 = 16'h0000;

        unique case (rs1)
            2'b00: read_data1 = x0_out;
            2'b01: read_data1 = x1_out;
            2'b10: read_data1 = x2_out;
            2'b11: read_data1 = x3_out;
            default: read_data1 = 16'h0000;
        endcase

        unique case (rs2)
            2'b00: read_data2 = x0_out;
            2'b01: read_data2 = x1_out;
            2'b10: read_data2 = x2_out;
            2'b11: read_data2 = x3_out;
            default: read_data2 = 16'h0000;
        endcase
    end

endmodule
