module ram_m10k #(
    parameter int    DATA_W    = 32,
    parameter int    DEPTH     = 256,
    parameter string INIT_FILE = ""
) (
    input  logic                     clk,
    input  logic                     rst_n,
    input  logic [$clog2(DEPTH)-1:0] addr,    // índice de palabra
    input  logic [DATA_W-1:0]        wdata,
    input  logic                     we,
    input  logic                     valid,
    output logic                     ready,
    output logic [DATA_W-1:0]        rdata
);

  (* ramstyle = "M10K" *) logic [DATA_W-1:0] mem [0:DEPTH-1];

  // La inicialización desde archivo solo se usa en simulación; en la placa
  // el host carga las memorias por vJTAG.
`ifndef ALTERA_RESERVED_QIS
  initial begin
      if (INIT_FILE != "") begin
          $readmemh(INIT_FILE, mem);
      end
  end
`endif

  logic              rd_done;


  always_ff @(posedge clk) begin
    if (valid && we) begin
      mem[addr] <= wdata;
    end
    rdata <= mem[addr];
  end

  always_ff @(posedge clk or negedge rst_n) begin
    if (!rst_n) begin
      rd_done <= 1'b0;
    end
    else begin
      rd_done <= valid & ~we & ~rd_done;
    end
  end

  always_comb begin
    ready = valid & (we | rd_done);
  end

endmodule : ram_m10k
