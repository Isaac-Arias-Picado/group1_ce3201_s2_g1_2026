module mmio_router #(
  parameter int ADDR_W = 32,
  parameter int DATA_W = 32
) (
  // Manager side 
  input  logic [ADDR_W-1:0] mgr_addr,
  input  logic [DATA_W-1:0] mgr_wdata,
  input  logic              mgr_we,
  input  logic              mgr_valid,
  output logic              mgr_ready,
  output logic [DATA_W-1:0] mgr_rdata,

  // RAM 0x00000 - 0x1FFFF
  output logic              ram_valid,
  input  logic              ram_ready,
  input  logic [DATA_W-1:0] ram_rdata,

  // Register bank 0x20000 - 0x2007C
  output logic              regs_valid,
  input  logic              regs_ready,
  input  logic [DATA_W-1:0] regs_rdata,

  // LEDR 0x30000
  output logic              ledr_valid,
  input  logic              ledr_ready,
  input  logic [DATA_W-1:0] ledr_rdata,

  // HEX 0x30004
  output logic              hex_valid,
  input  logic              hex_ready,
  input  logic [DATA_W-1:0] hex_rdata,

  // CTRL/STATUS/TIMER_LIMIT/THRESHOLD 0x40000 - 0x4000C
  output logic              ctrl_valid,
  input  logic              ctrl_ready,
  input  logic [DATA_W-1:0] ctrl_rdata
);

  typedef enum logic [2:0] {
    T_NONE = 3'd0,
    T_RAM  = 3'd1,
    T_REGS = 3'd2,
    T_LEDR = 3'd3,
    T_HEX  = 3'd4,
    T_CTRL = 3'd5
  } target_t;

  target_t target;

  // Address decode 
  always_comb begin
    if (mgr_addr[ADDR_W-1:17] == '0) begin
      target = T_RAM;
    end else if (mgr_addr[ADDR_W-1:7] == (ADDR_W-7)'(32'h20000 >> 7)) begin
      target = T_REGS;
    end else if (mgr_addr[ADDR_W-1:2] == (ADDR_W-2)'(32'h30000 >> 2)) begin
      target = T_LEDR;
    end else if (mgr_addr[ADDR_W-1:2] == (ADDR_W-2)'(32'h30004 >> 2)) begin
      target = T_HEX;
    end else if (mgr_addr[ADDR_W-1:4] == (ADDR_W-4)'(32'h40000 >> 4)) begin
      target = T_CTRL;
    end else begin
      target = T_NONE;
    end
  end

  // Valid fan-out, ready/rdata return mux
  always_comb begin
    ram_valid  = 1'b0;
    regs_valid = 1'b0;
    ledr_valid = 1'b0;
    hex_valid  = 1'b0;
    ctrl_valid = 1'b0;
    mgr_ready  = 1'b0;
    mgr_rdata  = '0;

    unique case (target)
      T_RAM: begin
        ram_valid = mgr_valid;
        mgr_ready = ram_ready;
        mgr_rdata = ram_rdata;
      end
      T_REGS: begin
        regs_valid = mgr_valid;
        mgr_ready  = regs_ready;
        mgr_rdata  = regs_rdata;
      end
      T_LEDR: begin
        ledr_valid = mgr_valid;
        mgr_ready  = ledr_ready;
        mgr_rdata  = ledr_rdata;
      end
      T_HEX: begin
        hex_valid = mgr_valid;
        mgr_ready = hex_ready;
        mgr_rdata = hex_rdata;
      end
      T_CTRL: begin
        ctrl_valid = mgr_valid;
        mgr_ready  = ctrl_ready;
        mgr_rdata  = ctrl_rdata;
      end

      // al leer fuera de limites 
      T_NONE: begin
        mgr_ready = 1'b1;
        mgr_rdata = '0;
      end
      default: begin
        mgr_ready = 1'b1;
        mgr_rdata = '0;
      end
    endcase
  end

endmodule : mmio_router