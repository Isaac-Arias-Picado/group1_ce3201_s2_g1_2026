module display_mux
    import alu_types_pkg::*;
(
    input  logic             modo,
    input  logic             key0,
    input  alu_op_t          op,
    input  logic [3:0]       bcd_src_a,
    input  logic [3:0]       bcd_src_b,
    input  logic [3:0]       bcd_result_a,
    input  flags_t           flags_a,
    input  logic [2:0][3:0]  bcd_operand,
    input  logic [2:0][3:0]  bcd_const,
    input  logic [2:0][3:0]  bcd_result_b,
    input  flags_t           flags_b,
    output logic [5:0][6:0]  hex_out,
    output logic [9:0]       ledr_out
);

    logic [5:0][3:0] digit_array;
    logic [5:0]       blank_array;
    flags_t           active_flags;

    always_comb begin
        unique case (modo)
            1'b0: begin
                digit_array[5] = bcd_src_b;
                blank_array[5] = 1'b0;
                digit_array[4] = bcd_src_a;
                blank_array[4] = 1'b0;
                digit_array[3] = 4'(op);
                blank_array[3] = 1'b0;
                digit_array[2] = 4'd0;
                blank_array[2] = 1'b1;
                digit_array[1] = 4'd0;
                blank_array[1] = 1'b1;
                digit_array[0] = bcd_result_a;
                blank_array[0] = 1'b0;
            end
            1'b1: begin
                unique case (key0)
                    1'b1: begin
                        digit_array[5] = bcd_operand[2];
                        blank_array[5] = 1'b0;
                        digit_array[4] = bcd_operand[1];
                        blank_array[4] = 1'b0;
                        digit_array[3] = bcd_operand[0];
                        blank_array[3] = 1'b0;
                        digit_array[2] = bcd_const[2];
                        blank_array[2] = 1'b0;
                        digit_array[1] = bcd_const[1];
                        blank_array[1] = 1'b0;
                        digit_array[0] = bcd_const[0];
                        blank_array[0] = 1'b0;
                    end
                    1'b0: begin
                        digit_array[5] = 4'd0;
                        blank_array[5] = 1'b1;
                        digit_array[4] = 4'd0;
                        blank_array[4] = 1'b1;
                        digit_array[3] = 4'd0;
                        blank_array[3] = 1'b1;
                        digit_array[2] = bcd_result_b[2];
                        blank_array[2] = 1'b0;
                        digit_array[1] = bcd_result_b[1];
                        blank_array[1] = 1'b0;
                        digit_array[0] = bcd_result_b[0];
                        blank_array[0] = 1'b0;
                    end
                    default: begin
                        digit_array = '0;
                        blank_array = 6'b111111;
                    end
                endcase
            end
            default: begin
                digit_array = '0;
                blank_array = 6'b111111;
            end
        endcase
    end

    always_comb begin
        unique case (modo)
            1'b0:    active_flags = flags_a;
            1'b1:    active_flags = flags_b;
            default: active_flags = flags_a;
        endcase
    end

    assign ledr_out[0] = active_flags.Zero;
    assign ledr_out[1] = active_flags.Negative;
    assign ledr_out[2] = active_flags.Carry;
    assign ledr_out[3] = active_flags.Overflow;
    assign ledr_out[4] = active_flags.Negative;
    assign ledr_out[9:5] = 5'b0;

    genvar i;
    generate
        for (i = 0; i < 6; i++) begin : gen_seg7
            seg7_decoder u_seg7 (
                .bcd_digit (digit_array[i]),
                .blank     (blank_array[i]),
                .seg_out   (hex_out[i])
            );
        end
    endgenerate

endmodule
