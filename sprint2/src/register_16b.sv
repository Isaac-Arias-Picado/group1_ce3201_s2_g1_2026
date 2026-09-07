module register_16b (
    input  logic        clk,
    input  logic        rst_n,
    input  logic        write_en,
    input  logic [15:0] data_in,
    output logic [15:0] data_out
);

    logic [15:0] reg_value;

    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            reg_value <= 16'h0000;
        end
        else if (write_en) begin
            reg_value <= data_in;
        end
    end

    assign data_out = reg_value;

endmodule
