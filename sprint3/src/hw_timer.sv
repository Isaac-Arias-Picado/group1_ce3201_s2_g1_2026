module hw_timer #(
  parameter int WIDTH = 32
) (
  input  logic             clk,
  input  logic             rst_n,

  input  logic             start,        // CTRL[0] write pulse
  input  logic             soft_reset,   // CTRL[1] write pulse
  input  logic             busy,         // STATUS[0]
  input  logic [WIDTH-1:0] timer_limit,  // TIMER_LIMIT register

  output logic [WIDTH-1:0] count,
  output logic             timeout       // STATUS[2], sticky until start/soft_reset
);

  logic limit_hit;

  always_comb begin
    limit_hit = busy & ~timeout & (count == timer_limit);
  end

  always_ff @(posedge clk or negedge rst_n) begin
    if (!rst_n) begin
      count   <= '0;
      timeout <= 1'b0;
    end else if (start || soft_reset) begin
      count   <= '0;
      timeout <= 1'b0;
    end else begin
      if (limit_hit) begin
        timeout <= 1'b1;
      end
      if (busy && !timeout && !limit_hit) begin
        count <= count + 1'b1;
      end
    end
  end

endmodule : hw_timer