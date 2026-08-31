module ctrl_decoder
    import alu_types_pkg::*;
(
    input  logic [3:0] sw_ctrl,
    input  logic [2:0] src0_raw,
    input  logic [2:0] src1_raw,
    output alu_op_t     op,
    output logic        modo,
    output logic [2:0]  src_a_modo_a,
    output logic [2:0]  src_b_modo_a,
    output logic [7:0]  operand_8bit
);

    logic [5:0] concat_6bit;

    assign op = alu_op_t'(sw_ctrl[2:0]);

    assign src_a_modo_a = src0_raw;
    assign src_b_modo_a = src1_raw;

    assign concat_6bit = {src1_raw, src0_raw};
    assign operand_8bit = {{2{concat_6bit[5]}}, concat_6bit};

    always_comb begin
        unique case (sw_ctrl[3])
            1'b0:    modo = 1'b0;
            1'b1:    modo = 1'b1;
            default: modo = 1'b0;
        endcase
    end

endmodule
