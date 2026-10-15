module control_regs (
    input  logic        clk,
    input  logic        rst_n,

    input  logic [3:0]  addr_offset,
    input  logic [31:0] wdata,
    input  logic        we,
    input  logic        valid,
    output logic        ready,
    output logic [31:0] rdata,

    output logic        start,
    output logic        soft_reset,
    output logic [31:0] timer_limit,
    output logic [31:0] threshold,

    input  logic        busy,
    input  logic        done_pulse,   // pulso desde custom_logic
    input  logic        timeout_raw,  // sticky desde hw_timer

    output logic        done_sticky,  // hacia STATUS[1]
    output logic        timeout_sticky // hacia STATUS[2]
);

    logic [31:0] timer_limit_reg, threshold_reg;

    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            timer_limit_reg <= '0;
            threshold_reg   <= '0;
        end else if (valid && we) begin
            case (addr_offset[3:2])
                2'b10: timer_limit_reg <= wdata;
                2'b11: threshold_reg   <= wdata;
                default: ;
            endcase
        end
    end

    // Pulsos de comando
    assign start      = valid && we && (addr_offset[3:2] == 2'b00) && wdata[0];
    assign soft_reset = valid && we && (addr_offset[3:2] == 2'b00) && wdata[1];

    // Flags sticky
    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            done_sticky    <= 1'b0;
            timeout_sticky <= 1'b0;
        end else if (start || soft_reset) begin
            done_sticky    <= 1'b0;
            timeout_sticky <= 1'b0;
        end else begin
            if (done_pulse)    done_sticky    <= 1'b1;
            if (timeout_raw)   timeout_sticky <= 1'b1;
        end
    end

    always_comb begin
        rdata = '0;
        case (addr_offset[3:2])
            2'b00: rdata = 32'b0;
            2'b01: rdata = {29'b0, timeout_sticky, done_sticky, busy};
            2'b10: rdata = timer_limit_reg;
            2'b11: rdata = threshold_reg;
            default: rdata = '0;
        endcase
    end

    assign ready        = 1'b1;
    assign timer_limit  = timer_limit_reg;
    assign threshold    = threshold_reg;

endmodule