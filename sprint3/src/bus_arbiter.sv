module bus_arbiter #(
  parameter int ADDR_W = 32,
  parameter int DATA_W = 32
) (
  input  logic              clk,
  input  logic              rst_n,

  // Manager 0: vJTAG 
  input  logic [ADDR_W-1:0] vjtag_addr,
  input  logic [DATA_W-1:0] vjtag_wdata,
  input  logic              vjtag_we,
  input  logic              vjtag_valid,
  output logic              vjtag_ready,
  output logic [DATA_W-1:0] vjtag_rdata,

  // Manager 1: custom FSM
  input  logic [ADDR_W-1:0] fsm_addr,
  input  logic [DATA_W-1:0] fsm_wdata,
  input  logic              fsm_we,
  input  logic              fsm_valid,
  input  logic              fsm_block,
  output logic              fsm_ready,
  output logic [DATA_W-1:0] fsm_rdata,

  // Shared bus towards mmio_router
  output logic [ADDR_W-1:0] bus_addr,
  output logic [DATA_W-1:0] bus_wdata,
  output logic              bus_we,
  output logic              bus_valid,
  input  logic              bus_ready,
  input  logic [DATA_W-1:0] bus_rdata
);

  logic fsm_req;
  logic fsm_locked;
  logic grant_vjtag;
  logic grant_fsm;

  assign fsm_req = fsm_valid & ~fsm_block;

  always_ff @(posedge clk or negedge rst_n) begin
    if (!rst_n) begin
      fsm_locked <= 1'b0;
    end else begin
      fsm_locked <= grant_fsm & ~bus_ready;
    end
  end

  always_comb begin
    grant_vjtag = vjtag_valid & ~fsm_locked;
    grant_fsm   = fsm_req & ~grant_vjtag;
  end

  // Bus mux
  always_comb begin
    bus_addr  = '0;
    bus_wdata = '0;
    bus_we    = 1'b0;
    bus_valid = 1'b0;

    if (grant_vjtag) begin
      bus_addr  = vjtag_addr;
      bus_wdata = vjtag_wdata;
      bus_we    = vjtag_we;
      bus_valid = 1'b1;
    end else if (grant_fsm) begin
      bus_addr  = fsm_addr;
      bus_wdata = fsm_wdata;
      bus_we    = fsm_we;
      bus_valid = 1'b1;
    end
  end

  always_comb begin
    vjtag_ready = grant_vjtag & bus_ready;
    fsm_ready   = grant_fsm & bus_ready;
    vjtag_rdata = bus_rdata;
    fsm_rdata   = bus_rdata;
  end

endmodule : bus_arbiter