module reset_bridge (
    input  logic clk,
    input  logic async_rst,   // Reset asincronico (activo alto)
    output logic rst_n        // Reset sincronizado (activo bajo)
);

    logic meta_stable;
    logic sync_stable;

    always_ff @(posedge clk or posedge async_rst) begin
        if (async_rst) begin
            meta_stable <= 1'b0;
            sync_stable <= 1'b0;
        end
        else begin
            meta_stable <= 1'b1;
            sync_stable <= meta_stable;
        end
    end

    assign rst_n = sync_stable;

endmodule
