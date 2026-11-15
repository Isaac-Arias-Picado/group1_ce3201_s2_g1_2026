module bus_arbiter
  import bus_pkg::*;
#(
  parameter int ADDR_W = 32,
  parameter int DATA_W = 32
) (
  input  logic              clk,
  input  logic              rst_n,

  // Manager 0: vJTAG (prioridad más alta)
  input  logic [ADDR_W-1:0] vjtag_addr,
  input  logic [DATA_W-1:0] vjtag_wdata,
  input  logic              vjtag_we,
  input  logic              vjtag_valid,

  output logic              vjtag_ready,
  output logic [DATA_W-1:0] vjtag_rdata,

  // Manager 1: bus de datos del CPU
  input  logic [ADDR_W-1:0] data_addr,
  input  logic [DATA_W-1:0] data_wdata,
  input  logic              data_we,
  input  logic              data_valid,

  output logic              data_ready,
  output logic [DATA_W-1:0] data_rdata,

  // Manager 2: bus de instrucciones del CPU (solo lectura: sin we ni wdata)
  input  logic [ADDR_W-1:0] fetch_addr,
  input  logic              fetch_valid,

  output logic              fetch_ready,
  output logic [DATA_W-1:0] fetch_rdata,

  // Bus compartido hacia mmio_router
  output logic [ADDR_W-1:0] bus_addr,
  output logic [DATA_W-1:0] bus_wdata,
  output logic              bus_we,
  output logic              bus_valid,
  output mgr_id_t           bus_mgr_id,
  
  input  logic              bus_ready,
  input  logic [DATA_W-1:0] bus_rdata
);

  mgr_id_t grant;
  mgr_id_t owner;
  logic    locked;

  always_ff @(posedge clk or negedge rst_n) begin
      if (!rst_n) begin
          locked <= 1'b0;
          owner  <= MGR_NONE;
      end else begin
          locked <= bus_valid & ~bus_ready;
          owner  <= grant;
      end
  end

  always_comb begin
    if (locked) begin
      grant = owner;                 // transacción en curso: no se interrumpe
    end else if (vjtag_valid) begin
      grant = MGR_VJTAG;
    end else if (data_valid) begin
      grant = MGR_DATA;
    end else if (fetch_valid) begin
      grant = MGR_FETCH;
    end else begin
      grant = MGR_NONE;
    end
  end

  // Bus mux
  always_comb begin
      bus_addr   = '0;
      bus_wdata  = '0;
      bus_we     = 1'b0;
      bus_valid  = 1'b0;
      unique case (grant)
          MGR_VJTAG: begin
              bus_addr  = vjtag_addr;
              bus_wdata = vjtag_wdata;
              bus_we    = vjtag_we;
              bus_valid = vjtag_valid;
          end
          MGR_DATA: begin
              bus_addr  = data_addr;
              bus_wdata = data_wdata;
              bus_we    = data_we;
              bus_valid = data_valid;
          end
          MGR_FETCH: begin
            bus_addr  = fetch_addr;
            bus_valid = fetch_valid;   // we y wdata se quedan en 0
          end
          default: ;
      endcase
  end

  assign bus_mgr_id  = grant;

  assign vjtag_ready = (grant == MGR_VJTAG) & bus_ready;
  assign data_ready  = (grant == MGR_DATA)  & bus_ready;
  assign fetch_ready = (grant == MGR_FETCH) & bus_ready;

  assign vjtag_rdata = bus_rdata;
  assign data_rdata  = bus_rdata;
  assign fetch_rdata = bus_rdata;

endmodule : bus_arbiter
