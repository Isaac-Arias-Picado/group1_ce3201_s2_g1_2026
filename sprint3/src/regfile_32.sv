module regfile_32 #(
  parameter int DATA_W = 32
) (
  input  logic              clk,
  input  logic              rst_n,

  // MMIO subordinate port (0x20000 - 0x2007C)
  input  logic [6:0]        mmio_addr,
  input  logic [DATA_W-1:0] mmio_wdata,
  input  logic              mmio_we,
  input  logic              mmio_valid,
  output logic              mmio_ready,
  output logic [DATA_W-1:0] mmio_rdata,

  input  logic [4:0]        rs1_idx,
  input  logic [4:0]        rs2_idx,
  output logic [DATA_W-1:0] rs1_data,
  output logic [DATA_W-1:0] rs2_data
);

  logic [31:0]        reg_we;
  logic [4:0]         mmio_idx;
  logic [32*DATA_W-1:0] reg_flat;

  assign mmio_idx   = mmio_addr[6:2];
  assign mmio_ready = 1'b1;

  // x0 esta conectado a 0
  assign reg_flat[0 +: DATA_W] = '0;

  // Write enable decoder
  always_comb begin
    reg_we = '0;
    if (mmio_valid && mmio_we) begin
      reg_we[mmio_idx] = 1'b1;
    end
    reg_we[0] = 1'b0;
  end

  // x1..x31: instancuar los regustros (excluye 0)
  genvar i;
  generate
    for (i = 1; i < 32; i++) begin : g_reg
      register_nb #(
        .WIDTH(DATA_W)
      ) u_reg (
        .clk  (clk),
        .rst_n(rst_n),
        .we   (reg_we[i]),
        .d    (mmio_wdata),
        .q    (reg_flat[i*DATA_W +: DATA_W])
      );
    end
  endgenerate

  //muxes
  always_comb begin
    mmio_rdata = reg_flat[mmio_idx*DATA_W +: DATA_W];
    rs1_data   = reg_flat[rs1_idx*DATA_W +: DATA_W];
    rs2_data   = reg_flat[rs2_idx*DATA_W +: DATA_W];
  end

endmodule : regfile_32