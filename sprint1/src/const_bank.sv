module const_bank
    import alu_types_pkg::*;
(
    input  alu_op_t    op,
    output logic [7:0] const_out
);

    always_comb begin
        unique case (op)
            ADD:     const_out = 8'hFF;
            SUB:     const_out = 8'h01;
            AND:     const_out = 8'hAA;
            OR:      const_out = 8'h55;
            XOR:     const_out = 8'h0F;
            SLL:     const_out = 8'h04;
            SRL:     const_out = 8'h02;
            SRA:     const_out = 8'h03;
            default: const_out = 8'h00;
        endcase
    end

endmodule
