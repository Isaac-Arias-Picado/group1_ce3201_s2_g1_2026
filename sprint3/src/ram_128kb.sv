module ram_128kb #(
  parameter int DATA_W = 32,
  parameter int DEPTH  = 32768
) (
  input  logic              clk,
  input  logic              rst_n,

  // Port A: bus subordinate (0x00000 - 0x1FFFF), valid/ready
  input  logic [16:0]       a_addr,
  input  logic [DATA_W-1:0] a_wdata,
  input  logic              a_we,
  input  logic              a_valid,
  output logic              a_ready,
  output logic [DATA_W-1:0] a_rdata,

  // Port B: second native port (1-cycle synchronous read)
  input  logic [14:0]       b_waddr_raddr,
  input  logic [DATA_W-1:0] b_wdata,
  input  logic              b_we,
  output logic [DATA_W-1:0] b_rdata
);

  localparam int ADDR_W = $clog2(DEPTH);

  (* ramstyle = "M10K" *) logic [DATA_W-1:0] mem [0:DEPTH-1];

  logic [ADDR_W-1:0] a_word;
  logic              a_rd_done;

  assign a_word = a_addr[16:2];

  // Único bloque always_ff para ambas lecturas y escrituras
  always_ff @(posedge clk) begin
    // --- PUERTO A (Bus) ---
    if (a_valid && a_we) begin
      mem[a_word] <= a_wdata;
    end
    a_rdata <= mem[a_word];

    // --- PUERTO B (FSM) ---
    if (b_we) begin
      mem[b_waddr_raddr] <= b_wdata;
    end
    b_rdata <= mem[b_waddr_raddr];
  end

  // Lógica de ready para el bus (latencia de 2 ciclos en lectura)
  always_ff @(posedge clk or negedge rst_n) begin
    if (!rst_n) begin
      a_rd_done <= 1'b0;
    end else begin
      a_rd_done <= a_valid & ~a_we & ~a_rd_done;
    end
  end

  always_comb begin
    a_ready = a_valid & (a_we | a_rd_done);
  end

endmodule : ram_128kb