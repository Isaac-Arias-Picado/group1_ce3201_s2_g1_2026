module sync_double_flop (
    input  logic clk,
    input  logic rst_n,
    input  logic async_in,
    output logic sync_out
);

    logic meta_stable;
    logic sync_stable;

    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            meta_stable <= 1'b0;
            sync_stable <= 1'b0;
        end
        else begin
            meta_stable <= async_in;
            sync_stable <= meta_stable;
        end
    end

    assign sync_out = sync_stable;

endmodule
