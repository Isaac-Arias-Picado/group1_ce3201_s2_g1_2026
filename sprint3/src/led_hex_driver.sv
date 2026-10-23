module led_hex_driver (
    input  logic        clk,
    input  logic        rst_n,

    input  logic        ledr_valid,
    input  logic        ledr_we,
    input  logic [31:0] ledr_wdata,
    output logic        ledr_ready,
    output logic [31:0] ledr_rdata,

    input  logic        hex_valid,
    input  logic        hex_we,
    input  logic [31:0] hex_wdata,
    output logic        hex_ready,
    output logic [31:0] hex_rdata,

    output logic [9:0]  ledr_out,
    output logic [23:0] hex_out
);

    logic [9:0]  ledr_reg;
    logic [23:0] hex_reg;

    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            ledr_reg <= '0;
            hex_reg  <= '0;
        end else begin
            if (ledr_valid && ledr_we) ledr_reg <= ledr_wdata[9:0];
            if (hex_valid  && hex_we)  hex_reg  <= hex_wdata[23:0];
        end
    end

    assign ledr_ready = 1'b1;
    assign hex_ready  = 1'b1;
    assign ledr_rdata = {22'b0, ledr_reg};
    assign hex_rdata  = {8'b0, hex_reg};

    assign ledr_out = ledr_reg;
    assign hex_out  = hex_reg;

endmodule : led_hex_driver