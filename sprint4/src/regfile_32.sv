module regfile_32 #(
    parameter int DATA_W = 32
) (
    input  logic              clk,
    input  logic              rst_n,

    // Puerto de escritura (writeback del CPU)
    input  logic [4:0]        wr_idx,
    input  logic [DATA_W-1:0] wr_data,
    input  logic              wr_en,

    // Dos puertos de lectura combinacional (rs1, rs2)
    input  logic [4:0]        rs1_idx,
    input  logic [4:0]        rs2_idx,
    output logic [DATA_W-1:0] rs1_data,
    output logic [DATA_W-1:0] rs2_data
);

    logic [32*DATA_W-1:0] reg_flat;

    // x0 siempre cero: no es un registro, las escrituras a x0 se descartan
    assign reg_flat[0 +: DATA_W] = '0;

    // x1..x31 instanciados discretamente
    genvar i;
    generate
        for (i = 1; i < 32; i++) begin : g_reg
            register_nb #(
                .WIDTH(DATA_W)
            ) u_reg (
                .clk  (clk),
                .rst_n(rst_n),
                .we   (wr_en && (wr_idx == 5'(i))),
                .d    (wr_data),
                .q    (reg_flat[i*DATA_W +: DATA_W])
            );
        end
    endgenerate

    always_comb begin
        rs1_data = reg_flat[rs1_idx*DATA_W +: DATA_W];
        rs2_data = reg_flat[rs2_idx*DATA_W +: DATA_W];
    end

endmodule : regfile_32
