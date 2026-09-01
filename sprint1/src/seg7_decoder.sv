module seg7_decoder (
    input  logic [3:0] bcd_digit,
    input  logic       blank,
    output logic [6:0] seg_out
);

    always_comb begin
        if (blank) begin
            seg_out = 7'b1111111;
        end else begin
            unique case (bcd_digit)
                4'd0:    seg_out = 7'b1000000;
                4'd1:    seg_out = 7'b1111001;
                4'd2:    seg_out = 7'b0100100;
                4'd3:    seg_out = 7'b0110000;
                4'd4:    seg_out = 7'b0011001;
                4'd5:    seg_out = 7'b0010010;
                4'd6:    seg_out = 7'b0000010;
                4'd7:    seg_out = 7'b1111000;
                4'd8:    seg_out = 7'b0000000;
                4'd9:    seg_out = 7'b0010000;
                default: seg_out = 7'b1111111;
            endcase
        end
    end

endmodule
