module control_regs import bus_pkg::*; (
    input  logic        clk,
    input  logic        rst_n,

    input  logic [2:0]  reg_idx,         // bus_addr[4:2]: registro dentro de 0x50000..0x5001C
    input  logic [31:0] wdata,
    input  logic        we,
    input  logic        valid,
    output logic        ready,
    output logic [31:0] rdata,

    output logic        start,
    output logic        soft_reset,

    input  logic        busy,            // = cpu_run
    output logic        done_sticky      // STATUS[1] (set por FW)
);

    logic [31:0] threshold_reg, img_size_reg;
    logic        ctrl_wr;
    logic        done_wr;

    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            threshold_reg <= '0;
            img_size_reg  <= '0;
        end else if (valid && we) begin
            case (reg_idx)
                CREG_THRESHOLD: threshold_reg <= wdata;   // 0x5000C
                CREG_IMG_SIZE:  img_size_reg  <= wdata;   // 0x50010
                default: ;
            endcase
        end
    end

    // CTRL: start solo tiene efecto con el CPU inactivo (protección durante la ejecución).
    // soft_reset aborta la ejecución en cualquier momento.
    assign ctrl_wr    = valid && we && (reg_idx == CREG_CTRL);
    assign start      = ctrl_wr && wdata[CTRL_START_BIT] && !busy;
    assign soft_reset = ctrl_wr && wdata[CTRL_SOFT_RESET_BIT];

    // FW escribe STATUS[1]=1 → done
    assign done_wr = valid && we && (reg_idx == CREG_STATUS) && wdata[STATUS_DONE_BIT];

    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n)                   done_sticky <= 1'b0;
        else if (start || soft_reset) done_sticky <= 1'b0;
        else if (done_wr)             done_sticky <= 1'b1;
    end

    always_comb begin
        rdata = '0;
        case (reg_idx)
            CREG_STATUS: begin
                rdata[STATUS_BUSY_BIT] = busy;
                rdata[STATUS_DONE_BIT] = done_sticky;
            end
            CREG_THRESHOLD: rdata = threshold_reg;
            CREG_IMG_SIZE:  rdata = img_size_reg;
            default:        rdata = '0;
        endcase
    end

    assign ready = 1'b1;

endmodule : control_regs
