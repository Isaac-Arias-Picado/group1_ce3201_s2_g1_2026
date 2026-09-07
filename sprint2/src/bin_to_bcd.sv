module bin_to_bcd #(
    parameter int WIDTH = 8,
    parameter int NUM_DIGITS = 3
) (
    input  logic [WIDTH-1:0]           bin_in,
    output logic [NUM_DIGITS-1:0][3:0] bcd_out
);

    function automatic logic [NUM_DIGITS-1:0][3:0] bin_to_bcd_f(
        input logic [WIDTH-1:0] value
    );
        logic [NUM_DIGITS-1:0][3:0] bcd;
        bcd = '0;
        for (int i = WIDTH-1; i >= 0; i--) begin
            for (int d = 0; d < NUM_DIGITS; d++) begin
                if (bcd[d] >= 5) begin
                    bcd[d] = bcd[d] + 4'd3;
                end
            end
            bcd = bcd << 1;
            bcd[0][0] = value[i];
        end
        return bcd;
    endfunction

    assign bcd_out = bin_to_bcd_f(bin_in);

endmodule
