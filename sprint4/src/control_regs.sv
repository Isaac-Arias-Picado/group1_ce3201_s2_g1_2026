module control_regs (
    input  logic        clk,
    input  logic        rst_n,

    input  logic [4:0]  addr_offset,     // [4:0]: cubre 0x00..0x1F
    input  logic [31:0] wdata,
    input  logic        we,
    input  logic        valid,
    output logic        ready,
    output logic [31:0] rdata,

    output logic        start,
    output logic        soft_reset,
    output logic [31:0] timer_limit,
    output logic [31:0] threshold,
    output logic [31:0] img_size,       

    input  logic        busy,            // = cpu_run
    input  logic        timeout_raw,     // desde hw_timer
    output logic        done_sticky,     // STATUS[1]  (set por FW)
    output logic        timeout_sticky   // STATUS[2]
);

    logic [31:0] timer_limit_reg, threshold_reg, img_size_reg;
    logic        done_wr;

    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            timer_limit_reg <= '0;
            threshold_reg   <= '0;
            img_size_reg    <= '0;
        end else if (valid && we) begin
            case (addr_offset[4:2])
                3'b010: timer_limit_reg <= wdata;   // 0x50008
                3'b011: threshold_reg   <= wdata;   // 0x5000C
                3'b100: img_size_reg    <= wdata;   // 0x50010
                default: ;
            endcase
        end
    end

    // CTRL pulses
    assign start      = valid && we && (addr_offset[4:2] == 3'b000) && wdata[0];
    assign soft_reset = valid && we && (addr_offset[4:2] == 3'b000) && wdata[1];

    // FW escribe STATUS[1]=1 → done
    assign done_wr = valid && we && (addr_offset[4:2] == 3'b001) && wdata[1];

    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            done_sticky    <= 1'b0;
            timeout_sticky <= 1'b0;
        end else if (start || soft_reset) begin
            done_sticky    <= 1'b0;
            timeout_sticky <= 1'b0;
        end else begin
            if (done_wr)       done_sticky    <= 1'b1;
            if (timeout_raw)   timeout_sticky <= 1'b1;
        end
    end

    always_comb begin
        rdata = '0;
        case (addr_offset[4:2])
            3'b000: rdata = 32'b0;
            3'b001: rdata = {29'b0, timeout_sticky, done_sticky, busy};
            3'b010: rdata = timer_limit_reg;
            3'b011: rdata = threshold_reg;
            3'b100: rdata = img_size_reg;
            default: rdata = '0;
        endcase
    end

    assign ready       = 1'b1;
    assign timer_limit = timer_limit_reg;
    assign threshold   = threshold_reg;
    assign img_size    = img_size_reg;

endmodule