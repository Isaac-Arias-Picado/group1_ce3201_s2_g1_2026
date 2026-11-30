// Registros de control del CPU: CTRL y THRESHOLD residen en control_regs del
// Sprint 3; este adaptador protege start con busy, genera done con la escritura
// del firmware en STATUS, deja 0x50008 en RAZ/WI y agrega IMG_SIZE.
module control_regs_rv32i
    import bus_pkg::*;
(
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

    logic        base_sel;
    logic [31:0] base_wdata;
    logic [31:0] base_rdata;
    logic        done_wr;
    logic [31:0] img_size_reg;
    logic [31:0] unused_timer_limit;
    logic [31:0] unused_threshold;
    logic        unused_timeout_sticky;
    logic        unused_base;

    // El modulo del Sprint 3 ocupa los primeros cuatro registros, salvo 0x50008
    assign base_sel = (reg_idx == CREG_CTRL) || (reg_idx == CREG_STATUS) || (reg_idx == CREG_THRESHOLD);

    // CTRL: start solo tiene efecto con el CPU inactivo (proteccion durante la ejecucion).
    // soft_reset aborta la ejecucion en cualquier momento.
    always_comb begin
        base_wdata = wdata;
        if (reg_idx == CREG_CTRL) begin
            base_wdata                      = '0;
            base_wdata[CTRL_START_BIT]      = wdata[CTRL_START_BIT] && !busy;
            base_wdata[CTRL_SOFT_RESET_BIT] = wdata[CTRL_SOFT_RESET_BIT];
        end
    end

    // FW escribe STATUS[1]=1: done
    assign done_wr = valid && we && (reg_idx == CREG_STATUS) && wdata[STATUS_DONE_BIT];

    control_regs u_base (
        .clk           (clk),
        .rst_n         (rst_n),
        .addr_offset   ({reg_idx[1:0], 2'b00}),
        .wdata         (base_wdata),
        .we            (we),
        .valid         (valid && base_sel),
        .ready         (ready),
        .rdata         (base_rdata),
        .start         (start),
        .soft_reset    (soft_reset),
        .timer_limit   (unused_timer_limit),
        .threshold     (unused_threshold),
        .busy          (busy),
        .done_pulse    (done_wr),
        .timeout_raw   (1'b0),
        .done_sticky   (done_sticky),
        .timeout_sticky(unused_timeout_sticky)
    );

    assign unused_base = &{1'b0, unused_timer_limit, unused_threshold, unused_timeout_sticky};

    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            img_size_reg <= '0;
        end else if (valid && we && (reg_idx == CREG_IMG_SIZE)) begin
            img_size_reg <= wdata;
        end
    end

    always_comb begin
        rdata = '0;
        if (base_sel) begin
            rdata = base_rdata;
        end else if (reg_idx == CREG_IMG_SIZE) begin
            rdata = img_size_reg;
        end
    end

endmodule : control_regs_rv32i
