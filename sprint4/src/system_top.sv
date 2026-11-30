module system_top #(
    parameter int    ADDR_W      = 32,
    parameter int    DATA_W      = 32,
    parameter int    IMEM_DEPTH  = bus_pkg::MMIO_IMEM_WORDS,
    parameter int    IMG_DEPTH   = bus_pkg::MMIO_IMG_WORDS,
    parameter int    HIST_DEPTH  = bus_pkg::MMIO_HIST_BINS,
    parameter string IMEM_INIT   = "",
    parameter string IMG_IN_INIT = ""
) (
    input  logic              clk,
    input  logic              rst_n,

    // Reloj del CPU. cpu_ce = 1 si cpu_clk tiene flanco en el flanco actual de clk.
    // Sin paso a paso: cpu_clk = clk y cpu_ce = 1.
    input  logic              cpu_clk,
    input  logic              cpu_ce,

    // Host (vJTAG). En prod: IP real. En E2E: TB.
    input  logic [ADDR_W-1:0] vjtag_addr,
    input  logic [DATA_W-1:0] vjtag_wdata,
    input  logic              vjtag_we,
    input  logic              vjtag_valid,
    output logic              vjtag_ready,
    output logic [DATA_W-1:0] vjtag_rdata,

    // Simulación únicamente: forzar bus_ready=0 mientras el CPU (fetch o data) tiene el grant.
    // En producción: tie 0.
    input  logic              stall_inject,

    // Debug / verificación
    output logic              illegal_instruction,
    output logic [31:0]       status_reg,
    output logic [31:0]       hex_out,
    output logic [9:0]        ledr_out,
    output logic              done_flag,
    output logic              busy_flag,

    // PC y estado de la FSM del CPU (displays HEX en paso a paso)
    output logic [31:0]       dbg_pc,
    output logic [3:0]        dbg_state
);

    import bus_pkg::*;

    // ---------------- CPU ----------------
    logic        cpu_imem_valid_raw, cpu_imem_ready;
    logic [31:0] cpu_imem_addr, cpu_imem_rdata;
    logic        cpu_dmem_valid_raw, cpu_dmem_ready;
    logic [31:0] cpu_dmem_addr, cpu_dmem_wdata, cpu_dmem_rdata;
    logic        cpu_dmem_we;

    // Peticiones y respuestas de cada bus del CPU del lado del arbitro
    logic        arb_fetch_valid, arb_fetch_ready;
    logic        arb_data_valid, arb_data_ready;
    logic [31:0] arb_fetch_rdata, arb_data_rdata;

    logic        cpu_run;
    logic        start_pulse, soft_reset_pulse;
    logic        done_sticky;
    logic        cpu_rst_q;
    logic        cpu_reset;

    // start y soft_reset reinician el CPU (PC = 0x0000_0000, AC 7) durante un ciclo.
    // Se registran para que el reset asíncrono del CPU no venga de lógica combinacional.
    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) cpu_rst_q <= 1'b0;
        else        cpu_rst_q <= start_pulse | soft_reset_pulse;
    end
    assign cpu_reset = ~rst_n | cpu_rst_q;

    rv32i_cpu u_cpu (
        .clk(cpu_clk), .reset(cpu_reset),
        .imem_valid(cpu_imem_valid_raw), .imem_ready(cpu_imem_ready),
        .imem_addr(cpu_imem_addr), .imem_rdata(cpu_imem_rdata),
        .dmem_valid(cpu_dmem_valid_raw), .dmem_ready(cpu_dmem_ready),
        .dmem_addr(cpu_dmem_addr), .dmem_we(cpu_dmem_we),
        .dmem_wdata(cpu_dmem_wdata), .dmem_rdata(cpu_dmem_rdata),
        .illegal_instruction(illegal_instruction),
        .dbg_pc(dbg_pc), .dbg_state(dbg_state)
    );

    // Gating con cpu_run (host puede bootloadear con CPU apagado)
    logic cpu_imem_valid;
    logic cpu_dmem_valid;
    assign cpu_imem_valid = cpu_imem_valid_raw & cpu_run;
    assign cpu_dmem_valid = cpu_dmem_valid_raw & cpu_run;

    // ---------------- Adaptadores para el paso a paso ----------------
    cpu_step_adapter u_fetch_step (
        .clk(clk), .cpu_reset(cpu_reset), .cpu_ce(cpu_ce),
        .cpu_valid(cpu_imem_valid), .cpu_ready(cpu_imem_ready),
        .cpu_rdata(cpu_imem_rdata),
        .bus_valid(arb_fetch_valid), .bus_ready(arb_fetch_ready),
        .bus_rdata(arb_fetch_rdata)
    );

    cpu_step_adapter u_data_step (
        .clk(clk), .cpu_reset(cpu_reset), .cpu_ce(cpu_ce),
        .cpu_valid(cpu_dmem_valid), .cpu_ready(cpu_dmem_ready),
        .cpu_rdata(cpu_dmem_rdata),
        .bus_valid(arb_data_valid), .bus_ready(arb_data_ready),
        .bus_rdata(arb_data_rdata)
    );

    // ---------------- Árbitro ----------------
    logic [31:0] bus_addr, bus_wdata, bus_rdata;
    logic        bus_we, bus_valid, bus_ready, bus_ready_gated;
    mgr_id_t     bus_mgr_id;

    // stall_inject: afecta los dos buses del CPU (FETCH y DATA), nunca al host.
    assign bus_ready_gated = bus_ready & ~(stall_inject & (bus_mgr_id != MGR_VJTAG));

    bus_arbiter u_arb (
        .clk(clk), .rst_n(rst_n),
        .vjtag_addr(vjtag_addr), .vjtag_wdata(vjtag_wdata),
        .vjtag_we(vjtag_we), .vjtag_valid(vjtag_valid),
        .vjtag_ready(vjtag_ready), .vjtag_rdata(vjtag_rdata),
        .data_addr(cpu_dmem_addr), .data_wdata(cpu_dmem_wdata),
        .data_we(cpu_dmem_we), .data_valid(arb_data_valid),
        .data_ready(arb_data_ready), .data_rdata(arb_data_rdata),
        .fetch_addr(cpu_imem_addr), .fetch_valid(arb_fetch_valid),
        .fetch_ready(arb_fetch_ready), .fetch_rdata(arb_fetch_rdata),
        .bus_addr(bus_addr), .bus_wdata(bus_wdata), .bus_we(bus_we),
        .bus_valid(bus_valid), .bus_mgr_id(bus_mgr_id),
        .bus_ready(bus_ready_gated), .bus_rdata(bus_rdata)
    );

    // ---------------- Router MMIO ----------------
    logic        imem_valid_s, imem_ready_s;
    logic        img_in_valid, img_in_ready;
    logic        img_out_valid, img_out_ready;
    logic        hist_valid, hist_ready;
    logic [31:0] imem_rdata_s, img_in_rdata, img_out_rdata, hist_rdata;
    logic        ctrl_valid, ctrl_ready;
    logic [31:0] ctrl_rdata;

    // --- Registro HEX (captura sw a 0x40004 del firmware) ---
    logic        hex_valid_s;
    logic [31:0] hex_reg_q;
    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) hex_reg_q <= '0;
        else if (hex_valid_s && bus_we) hex_reg_q <= bus_wdata;
    end
    assign hex_out = hex_reg_q;

    // --- Registro LEDR (0x40000, LEDR_WIDTH LEDs) ---
    logic                   ledr_valid_s;
    logic [LEDR_WIDTH-1:0]  ledr_reg_q;
    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) ledr_reg_q <= '0;
        else if (ledr_valid_s && bus_we) ledr_reg_q <= bus_wdata[LEDR_WIDTH-1:0];
    end
    assign ledr_out = ledr_reg_q;

    mmio_router u_router (
        .mgr_addr(bus_addr), .mgr_we(bus_we), .mgr_valid(bus_valid),
        .mgr_id(bus_mgr_id), .cpu_run(cpu_run),
        .mgr_ready(bus_ready), .mgr_rdata(bus_rdata),
        .imem_valid(imem_valid_s), .imem_ready(imem_ready_s), .imem_rdata(imem_rdata_s),
        .img_in_valid(img_in_valid), .img_in_ready(img_in_ready), .img_in_rdata(img_in_rdata),
        .img_out_valid(img_out_valid), .img_out_ready(img_out_ready), .img_out_rdata(img_out_rdata),
        .hist_valid(hist_valid), .hist_ready(hist_ready), .hist_rdata(hist_rdata),
        .ledr_valid(ledr_valid_s), .ledr_ready(1'b1), .ledr_rdata(32'(ledr_reg_q)),
        .hex_valid(hex_valid_s), .hex_ready(1'b1), .hex_rdata(hex_reg_q),
        .ctrl_valid(ctrl_valid), .ctrl_ready(ctrl_ready), .ctrl_rdata(ctrl_rdata)
    );

    // ---------------- Memorias M10K ----------------
    // Índice de palabra = bits de dirección menos base:
    //   IMEM    0x00000..0x01FFF  → bus_addr[12:2]
    //   IMG_IN  0x10000..0x1FFFF  → bus_addr[15:2]
    //   IMG_OUT 0x20000..0x2FFFF  → bus_addr[15:2]
    //   HIST    0x30000..0x303FC  → bus_addr[ 9:2]
    localparam int IMEM_IDX_W = $clog2(IMEM_DEPTH);
    localparam int IMG_IDX_W  = $clog2(IMG_DEPTH);
    localparam int HIST_IDX_W = $clog2(HIST_DEPTH);

    ram_m10k #(.DATA_W(32), .DEPTH(IMEM_DEPTH), .INIT_FILE(IMEM_INIT)) u_imem (
        .clk(clk), .rst_n(rst_n),
        .addr(bus_addr[IMEM_IDX_W+1:2]), .wdata(bus_wdata), .we(bus_we),
        .valid(imem_valid_s), .ready(imem_ready_s), .rdata(imem_rdata_s)
    );

    ram_m10k #(.DATA_W(32), .DEPTH(IMG_DEPTH), .INIT_FILE(IMG_IN_INIT)) u_img_in (
        .clk(clk), .rst_n(rst_n),
        .addr(bus_addr[IMG_IDX_W+1:2]), .wdata(bus_wdata), .we(bus_we),
        .valid(img_in_valid), .ready(img_in_ready), .rdata(img_in_rdata)
    );

    ram_m10k #(.DATA_W(32), .DEPTH(IMG_DEPTH), .INIT_FILE("")) u_img_out (
        .clk(clk), .rst_n(rst_n),
        .addr(bus_addr[IMG_IDX_W+1:2]), .wdata(bus_wdata), .we(bus_we),
        .valid(img_out_valid), .ready(img_out_ready), .rdata(img_out_rdata)
    );

    ram_m10k #(.DATA_W(32), .DEPTH(HIST_DEPTH), .INIT_FILE("")) u_hist (
        .clk(clk), .rst_n(rst_n),
        .addr(bus_addr[HIST_IDX_W+1:2]), .wdata(bus_wdata), .we(bus_we),
        .valid(hist_valid), .ready(hist_ready), .rdata(hist_rdata)
    );

    // ---------------- Registros de control ----------------
    // THRESHOLD e IMG_SIZE solo se leen por el bus (firmware), no tienen salida física.
    control_regs_rv32i u_cregs (
        .clk(clk), .rst_n(rst_n),
        .reg_idx(bus_addr[MMIO_CTRL_ADDR_BITS-1:2]),
        .wdata(bus_wdata), .we(bus_we), .valid(ctrl_valid),
        .ready(ctrl_ready), .rdata(ctrl_rdata),
        .start(start_pulse), .soft_reset(soft_reset_pulse),
        .busy(cpu_run), .done_sticky(done_sticky)
    );

    // ---------------- cpu_run: set por start, clear por done/soft_reset
    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n)                             cpu_run <= 1'b0;
        else if (start_pulse)                   cpu_run <= 1'b1;
        else if (done_sticky || soft_reset_pulse) cpu_run <= 1'b0;
    end

    always_comb begin
        status_reg                  = '0;
        status_reg[STATUS_BUSY_BIT] = cpu_run;
        status_reg[STATUS_DONE_BIT] = done_sticky;
    end
    assign done_flag  = done_sticky;
    assign busy_flag  = cpu_run;

endmodule : system_top
