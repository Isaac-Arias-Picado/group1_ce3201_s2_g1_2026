module mmio_router import bus_pkg::*; #(
  parameter int ADDR_W = 32,
  parameter int DATA_W = 32
) (
  // Manager side
  input  logic [ADDR_W-1:0] mgr_addr,
  input  logic              mgr_we,
  input  logic              mgr_valid,
  input mgr_id_t            mgr_id,
  input logic               cpu_run,
  output logic              mgr_ready,
  output logic [DATA_W-1:0] mgr_rdata,

  // IMEM 0X00000 - 0X01FFF
  output logic              imem_valid,
  input logic               imem_ready,
  input logic [DATA_W-1:0]  imem_rdata,
  
  // IMG_IN 0X10000 - 0X1FFFF
  output logic              img_in_valid,
  input logic               img_in_ready,
  input logic [DATA_W-1:0]  img_in_rdata,

  // IMG_OUT 0X20000 - 0X2FFFF
  output logic              img_out_valid,
  input logic               img_out_ready,
  input logic [DATA_W-1:0]  img_out_rdata,

  // HIST 0X30000 - 0X303FC
  output logic              hist_valid,
  input logic               hist_ready,
  input logic [DATA_W-1:0]  hist_rdata,

  // LEDR 0x40000
  output logic              ledr_valid,
  input  logic              ledr_ready,
  input  logic [DATA_W-1:0] ledr_rdata,

  // HEX 0x40004
  output logic              hex_valid,
  input  logic              hex_ready,
  input  logic [DATA_W-1:0] hex_rdata,

  // CTRL/STATUS/THRESHOLD/IMG_SIZE 0x50000 - 0x5001F
  output logic              ctrl_valid,
  input  logic              ctrl_ready,
  input  logic [DATA_W-1:0] ctrl_rdata
);

  typedef enum logic [2:0] {
    T_NONE = 3'd0,
    T_IMEM  = 3'd1,
    T_IMG_IN = 3'd2,
    T_IMG_OUT = 3'd3,
    T_HIST = 3'd4,
    T_LEDR = 3'd5,
    T_HEX  = 3'd6,
    T_CTRL = 3'd7
  } target_t;

  // Los bits [1:0] no participan en la decodificación: todas las regiones
  // están alineadas a palabra de 32 bits.
  logic unused_addr_bits;
  assign unused_addr_bits = &{1'b0, mgr_addr[1:0]};

  target_t target_raw;
  target_t target;
  logic    wr_allowed;
  logic    ctrl_wr_allowed;
  logic    access_ok;
  logic is_host;
  logic is_cpu;

  // Address decode
  always_comb begin
    if (region_hit(mgr_addr, IMEM_BASE, MMIO_IMEM_ADDR_BITS)) begin
        target_raw = T_IMEM;                       // 0x00000-0x01FFF
    end else if (region_hit(mgr_addr, IMG_IN_BASE, MMIO_IMG_ADDR_BITS)) begin
        target_raw = T_IMG_IN;                     // 0x10000-0x1FFFF
    end else if (region_hit(mgr_addr, IMG_OUT_BASE, MMIO_IMG_ADDR_BITS)) begin
        target_raw = T_IMG_OUT;                    // 0x20000-0x2FFFF
    end else if (region_hit(mgr_addr, HIST_BASE, MMIO_HIST_ADDR_BITS)) begin
        target_raw = T_HIST;                       // 0x30000-0x303FC
    end else if (region_hit(mgr_addr, LEDR_ADDR, MMIO_WORD_ADDR_LSB)) begin
        target_raw = T_LEDR;                       // 0x40000
    end else if (region_hit(mgr_addr, HEX_ADDR, MMIO_WORD_ADDR_LSB)) begin
        target_raw = T_HEX;                        // 0x40004
    end else if (region_hit(mgr_addr, CTRL_BASE, MMIO_CTRL_ADDR_BITS)) begin
        target_raw = T_CTRL;                       // 0x50000-0x5001F
    end else begin
        target_raw = T_NONE;
    end
  end

  always_comb begin
      if ((mgr_id == MGR_FETCH) && (target_raw != T_IMEM)) begin
          target = T_NONE;      // PC fuera de la RAM de instrucciones -> lee 0 -> ilegal
      end else if ((mgr_id == MGR_DATA) && (target_raw == T_IMEM)) begin
          target = T_NONE;      // CPU solo accede a IMEM por fetch: datos -> RAZ/WI
      end else begin
          target = target_raw;
      end
  end

  assign is_host = (mgr_id == MGR_VJTAG);
  assign is_cpu  = (mgr_id == MGR_DATA);

  always_comb begin
      wr_allowed = 1'b0;
      unique case (target)
          T_IMEM:            wr_allowed = is_host & ~cpu_run;
          T_IMG_IN:          wr_allowed = is_host;
          T_IMG_OUT, T_HIST: wr_allowed = is_cpu;
          T_LEDR, T_HEX:     wr_allowed = is_host | is_cpu;
          T_CTRL:            wr_allowed = ctrl_wr_allowed;
          default:           wr_allowed = 1'b0;                 // T_NONE: WI
      endcase
  end

  assign access_ok = ~mgr_we | wr_allowed;

  always_comb begin
      unique case (mgr_addr[MMIO_CTRL_ADDR_BITS-1:MMIO_WORD_ADDR_LSB])
          CREG_CTRL:       ctrl_wr_allowed = is_host;   // 0x50000 CTRL       (host W,  CPU RO)
          CREG_STATUS:     ctrl_wr_allowed = is_cpu;    // 0x50004 STATUS     (host RO, CPU W)
          CREG_THRESHOLD:  ctrl_wr_allowed = is_host;   // 0x5000C THRESHOLD  (host W,  CPU RO)
          CREG_IMG_SIZE:   ctrl_wr_allowed = is_host;   // 0x50010 IMG_SIZE   (host W,  CPU RO)
          default:         ctrl_wr_allowed = 1'b0;      // 0x50008, 0x50014..0x5001C: no existen
      endcase
  end

  // Valid fan-out, ready/rdata return mux
  always_comb begin
    imem_valid    = 1'b0;
    img_in_valid  = 1'b0;
    img_out_valid = 1'b0;
    hist_valid = 1'b0;
    ledr_valid = 1'b0;
    hex_valid = 1'b0;
    ctrl_valid = 1'b0;
    mgr_ready     = 1'b1;
    mgr_rdata     = '0;

    if (access_ok) begin
        unique case (target)
            T_IMEM: begin
                imem_valid = mgr_valid;
                mgr_ready  = imem_ready;
                mgr_rdata  = imem_rdata;
            end
            T_IMG_IN: begin
                img_in_valid = mgr_valid;
                mgr_ready    = img_in_ready;
                mgr_rdata    = img_in_rdata;
            end
            T_IMG_OUT: begin
                img_out_valid = mgr_valid;
                mgr_ready    = img_out_ready;
                mgr_rdata    = img_out_rdata;
            end
            T_HIST: begin
                hist_valid = mgr_valid;
                mgr_ready    = hist_ready;
                mgr_rdata    = hist_rdata;
            end
            T_LEDR: begin
                ledr_valid = mgr_valid;
                mgr_ready    = ledr_ready;
                mgr_rdata    = ledr_rdata;
            end
            T_HEX: begin
                hex_valid = mgr_valid;
                mgr_ready    = hex_ready;
                mgr_rdata    = hex_rdata;
            end
            T_CTRL: begin
                ctrl_valid = mgr_valid;
                mgr_ready    = ctrl_ready;
                mgr_rdata    = ctrl_rdata;
            end
            default: ;
        endcase
    end
end

endmodule : mmio_router
