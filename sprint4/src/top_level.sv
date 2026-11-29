module top_level (
    input  logic        CLOCK_50,
    input  logic [3:0]  KEY,
    input  logic [9:0]  SW,
    output logic [9:0]  LEDR,
    output logic [6:0]  HEX0,
    output logic [6:0]  HEX1,
    output logic [6:0]  HEX2,
    output logic [6:0]  HEX3,
    output logic [6:0]  HEX4,
    output logic [6:0]  HEX5
);

    localparam int HEX_DIGITS = 6;
    localparam int SEG_WIDTH  = 7;

    logic [31:0]                    hex_value;
    logic [31:0]                    hex_shown;
    logic [31:0]                    cpu_pc;
    logic [3:0]                     cpu_state;
    logic [HEX_DIGITS*SEG_WIDTH-1:0] hex_segments;

    logic cpu_clk;
    logic cpu_ce;
    logic sys_rst_n;

    // KEY[0] es asincrono: se sincroniza a CLOCK_50, que nunca se detiene.
    reset_bridge u_reset_bridge (
        .clk(CLOCK_50),
        .async_rst(~KEY[0]),
        .rst_n(sys_rst_n)
    );

    // Reloj del CPU. SW[0]: 0 = automatico (CLOCK_50), 1 = paso a paso con KEY[1].
    // El resto del sistema corre siempre con CLOCK_50.
    step_clock u_step_clock (
        .clk_50(CLOCK_50),
        .rst_n(sys_rst_n),
        .mode_step(SW[0]),
        .step_n(KEY[1]),
        .cpu_clk(cpu_clk),
        .cpu_ce(cpu_ce)
    );

    // ---------------- Virtual JTAG (dominio tck) ----------------
    logic        tck;
    logic        tdi;
    logic        tdo;
    logic [1:0]  ir_in;
    logic        vstate_cdr;
    logic        vstate_sdr;
    logic        vstate_udr;

    vjtag u_vjtag (
        .tdi(tdi),
        .tdo(tdo),
        .ir_in(ir_in),
        .ir_out(2'b00),
        .virtual_state_cdr(vstate_cdr),
        .virtual_state_sdr(vstate_sdr),
        .virtual_state_e1dr(),
        .virtual_state_pdr(),
        .virtual_state_e2dr(),
        .virtual_state_udr(vstate_udr),
        .virtual_state_cir(),
        .virtual_state_uir(),
        .tck(tck)
    );

    logic [31:0] jtag_addr;
    logic [31:0] jtag_data_out;
    logic [31:0] jtag_data_in;
    logic        jtag_write_toggle;

    vjtag_interface #(
        .AW(32),
        .DW(32)
    ) u_vjtag_interface (
        .tck(tck),
        .tdi(tdi),
        .aclr(KEY[0]),
        .ir_in(ir_in),
        .v_cdr(vstate_cdr),
        .v_sdr(vstate_sdr),
        .udr(vstate_udr),
        .addr_out(jtag_addr),
        .data_out(jtag_data_out),
        .data_in(jtag_data_in),
        .tdo(tdo),
        .debug_dr2(),
        .debug_dr1(),
        .jtag_write_toggle(jtag_write_toggle)
    );

    // ---------------- Puente tck -> CLOCK_50 ----------------
    logic [31:0] vjtag_addr;
    logic [31:0] vjtag_wdata;
    logic [31:0] vjtag_rdata;
    logic        vjtag_we;
    logic        vjtag_valid;
    logic        vjtag_ready;

    vjtag_bus_bridge #(
        .AW(32),
        .DW(32)
    ) u_vjtag_bus_bridge (
        .tck(tck),
        .aclr(KEY[0]),
        .clk(CLOCK_50),
        .rst_n(sys_rst_n),
        .ir_in(ir_in),
        .jtag_write_toggle(jtag_write_toggle),
        .jtag_addr(jtag_addr),
        .jtag_data_out(jtag_data_out),
        .jtag_data_in(jtag_data_in),
        .jtag_overrun(),
        .bus_addr(vjtag_addr),
        .bus_wdata(vjtag_wdata),
        .bus_we(vjtag_we),
        .bus_valid(vjtag_valid),
        .bus_ready(vjtag_ready),
        .bus_rdata(vjtag_rdata)
    );

    // ---------------- Sistema ----------------
    system_top u_system (
        .clk(CLOCK_50),
        .rst_n(sys_rst_n),
        .cpu_clk(cpu_clk),
        .cpu_ce(cpu_ce),
        .vjtag_addr(vjtag_addr),
        .vjtag_wdata(vjtag_wdata),
        .vjtag_we(vjtag_we),
        .vjtag_valid(vjtag_valid),
        .vjtag_ready(vjtag_ready),
        .vjtag_rdata(vjtag_rdata),
        .stall_inject(1'b0),
        .illegal_instruction(),
        .status_reg(),
        .hex_out(hex_value),
        .ledr_out(LEDR),
        .done_flag(),
        .busy_flag(),
        .dbg_pc(cpu_pc),
        .dbg_state(cpu_state)
    );

    // ---------------- Displays HEX en decimal ----------------
    // SW[1] = 0: indice de lectura del firmware.
    // SW[1] = 1: estado de la FSM (HEX5-HEX4) y PC en bytes (HEX3-HEX0).
    hex_view u_hex_view (
        .show_cpu(SW[1]),
        .hex_value(hex_value),
        .pc(cpu_pc),
        .state(cpu_state),
        .value(hex_shown)
    );

    hex_display #(
        .DIGITS(HEX_DIGITS)
    ) u_hex_display (
        .value(hex_shown),
        .segments(hex_segments)
    );

    assign HEX0 = hex_segments[0*SEG_WIDTH +: SEG_WIDTH];
    assign HEX1 = hex_segments[1*SEG_WIDTH +: SEG_WIDTH];
    assign HEX2 = hex_segments[2*SEG_WIDTH +: SEG_WIDTH];
    assign HEX3 = hex_segments[3*SEG_WIDTH +: SEG_WIDTH];
    assign HEX4 = hex_segments[4*SEG_WIDTH +: SEG_WIDTH];
    assign HEX5 = hex_segments[5*SEG_WIDTH +: SEG_WIDTH];

endmodule : top_level
