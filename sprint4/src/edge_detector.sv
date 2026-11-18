module edge_detector (
    input  logic clk,
    input  logic rst_n,
    input  logic sync_in,
    output logic pulse_out
);

    logic sync_delayed;

    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            sync_delayed <= 1'b0;
        end
        else begin
            sync_delayed <= sync_in;
        end
    end

    assign pulse_out = sync_in & ~sync_delayed;

endmodule
