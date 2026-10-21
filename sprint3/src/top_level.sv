module top_level 
    import alu_types_pkg::*;
(
    input  logic        CLOCK_50,
    input  logic [3:0]  KEY,
    input  logic [9:0]  SW,
    output logic [9:0]  LEDR,
    output logic [6:0]  HEX0, HEX1, HEX2, HEX3, HEX4, HEX5
`ifdef SIMULATION
    ,
    // Puertos exclusivos para simulación (ignorados en Quartus)
    input  logic        tck_ext,
    input  logic        tdi_ext,
    output logic        tdo_ext,
    input  logic [1:0]  ir_in_ext,
    input  logic        v_cdr_ext,
    input  logic        v_sdr_ext,
    input  logic        udr_ext
`endif
);

    // ==========================================
    // Reset
    // ==========================================
    logic rst_n;
    assign rst_n = KEY[0];

    // ==========================================
    // vJTAG
    // ==========================================
    logic        tck, tdi, tdo;
    logic [1:0]  ir_in;
    logic        v_cdr, v_sdr, udr;
    
    logic [31:0] jtag_addr, jtag_data_out, jtag_data_in;
    logic        jtag_write_toggle;
    logic        jtag_overrun;

    `ifdef SIMULATION
        // ==========================================
        // Lógica para SIMULACIÓN (QuestA)
        // ==========================================
        assign tck   = tck_ext;
        assign tdi   = tdi_ext;
        assign ir_in = ir_in_ext;
        assign v_cdr = v_cdr_ext;
        assign v_sdr = v_sdr_ext;
        assign udr   = udr_ext;
        assign tdo_ext = tdo;
    `else
        // ==========================================
        // Lógica para HARDWARE (Quartus)
        // ==========================================
        vjtag u_vjtag (
            .tdi(tdi), .tdo(tdo), .ir_in(ir_in), .ir_out(),
            .virtual_state_cdr(v_cdr), .virtual_state_sdr(v_sdr),
            .virtual_state_e1dr(), .virtual_state_pdr(), .virtual_state_e2dr(),
            .virtual_state_udr(udr), .virtual_state_cir(), .virtual_state_uir(),
            .tck(tck)
        );
    `endif

    vjtag_interface #(.AW(32), .DW(32)) u_vjtag_interface (
        .tck(tck), .tdi(tdi), .aclr(rst_n), .ir_in(ir_in),
        .v_sdr(v_sdr), .v_cdr(v_cdr), .udr(udr),
        .addr_out(jtag_addr), .data_out(jtag_data_out), .data_in(jtag_data_in),
        .tdo(tdo), .debug_dr1(), .debug_dr2(),
        .jtag_write_toggle(jtag_write_toggle)
    );

    logic [31:0] vjtag_bus_addr, vjtag_bus_wdata, vjtag_bus_rdata;
    logic        vjtag_bus_we, vjtag_bus_valid, vjtag_bus_ready;

    vjtag_bus_bridge u_bridge (
        .tck(tck), .aclr(rst_n),
        .clk(CLOCK_50), .rst_n(rst_n),
        .ir_in(ir_in),
        .jtag_write_toggle(jtag_write_toggle),
        .jtag_addr(jtag_addr), .jtag_data_out(jtag_data_out), .jtag_data_in(jtag_data_in),
        .jtag_overrun(jtag_overrun),
        .bus_addr(vjtag_bus_addr), .bus_wdata(vjtag_bus_wdata), .bus_we(vjtag_bus_we),
        .bus_valid(vjtag_bus_valid), .bus_ready(vjtag_bus_ready), .bus_rdata(vjtag_bus_rdata)
    );

    // ==========================================
    // Bus Arbiter
    // ==========================================
    logic [31:0] fsm_bus_addr, fsm_bus_wdata, fsm_bus_rdata;
    logic        fsm_bus_we, fsm_bus_valid, fsm_bus_ready, fsm_block;
    
    logic [31:0] bus_addr, bus_wdata, bus_rdata;
    logic        bus_we, bus_valid, bus_ready;

    bus_arbiter u_arbiter (
        .clk(CLOCK_50), .rst_n(rst_n),
        .vjtag_addr(vjtag_bus_addr), .vjtag_wdata(vjtag_bus_wdata), .vjtag_we(vjtag_bus_we),
        .vjtag_valid(vjtag_bus_valid), .vjtag_ready(vjtag_bus_ready), .vjtag_rdata(vjtag_bus_rdata),
        .fsm_addr(fsm_bus_addr), .fsm_wdata(fsm_bus_wdata), .fsm_we(fsm_bus_we),
        .fsm_valid(fsm_bus_valid), .fsm_block(fsm_block), .fsm_ready(fsm_bus_ready), .fsm_rdata(fsm_bus_rdata),
        .bus_addr(bus_addr), .bus_wdata(bus_wdata), .bus_we(bus_we),
        .bus_valid(bus_valid), .bus_ready(bus_ready), .bus_rdata(bus_rdata)
    );

    // ==========================================
    // MMIO Router
    // ==========================================
    logic        ram_valid, ram_ready;
    logic [31:0] ram_rdata;
    
    logic        regs_valid, regs_ready;
    logic [31:0] regs_rdata;
    
    logic        ledr_valid, ledr_ready, hex_valid, hex_ready;
    logic [31:0] ledr_rdata, hex_rdata;
    
    logic        ctrl_valid, ctrl_ready;
    logic [31:0] ctrl_rdata;

    mmio_router u_router (
        .mgr_addr(bus_addr), .mgr_wdata(bus_wdata), .mgr_we(bus_we), .mgr_valid(bus_valid),
        .mgr_ready(bus_ready), .mgr_rdata(bus_rdata),
        .ram_valid(ram_valid), .ram_ready(ram_ready), .ram_rdata(ram_rdata),
        .regs_valid(regs_valid), .regs_ready(regs_ready), .regs_rdata(regs_rdata),
        .ledr_valid(ledr_valid), .ledr_ready(ledr_ready), .ledr_rdata(ledr_rdata),
        .hex_valid(hex_valid), .hex_ready(hex_ready), .hex_rdata(hex_rdata),
        .ctrl_valid(ctrl_valid), .ctrl_ready(ctrl_ready), .ctrl_rdata(ctrl_rdata)
    );

    // ==========================================
    // Subordinates
    // ==========================================
    
    // RAM
    ram_128kb u_ram (
        .clk(CLOCK_50), .rst_n(rst_n),
        .a_addr(bus_addr[16:0]), .a_wdata(bus_wdata), .a_we(bus_we), .a_valid(ram_valid),
        .a_ready(ram_ready), .a_rdata(ram_rdata),
        .b_waddr_raddr(15'b0), .b_wdata(32'b0), .b_we(1'b0), .b_rdata()
    );

    // Regfile
    logic [4:0]  rf_rs1_idx, rf_rs2_idx, rf_waddr;
    logic [31:0] rf_rs1_data, rf_rs2_data, rf_wdata;
    logic        rf_we;

    regfile_32 u_regfile (
        .clk(CLOCK_50), .rst_n(rst_n),
        .mmio_addr(bus_addr[6:0]), .mmio_wdata(bus_wdata), .mmio_we(bus_we), .mmio_valid(regs_valid),
        .mmio_ready(regs_ready), .mmio_rdata(regs_rdata),
        .fsm_waddr(rf_waddr), .fsm_wdata(rf_wdata), .fsm_we(rf_we),
        .rs1_idx(rf_rs1_idx), .rs2_idx(rf_rs2_idx), .rs1_data(rf_rs1_data), .rs2_data(rf_rs2_data)
    );

    // Control Regs
    logic        start, soft_reset, fsm_busy, fsm_done, timeout_raw;
    logic [31:0] timer_limit, threshold;
    
    control_regs u_ctrl (
        .clk(CLOCK_50), .rst_n(rst_n),
        .addr_offset(bus_addr[3:0]), .wdata(bus_wdata), .we(bus_we), .valid(ctrl_valid),
        .ready(ctrl_ready), .rdata(ctrl_rdata),
        .start(start), .soft_reset(soft_reset), .timer_limit(timer_limit), .threshold(threshold),
        .busy(fsm_busy), .done_pulse(fsm_done), .timeout_raw(timeout_raw),
        .done_sticky(), .timeout_sticky()
    );

    // LED/HEX Driver
    logic [9:0]  ledr_val;
    logic [23:0] hex_val;

    led_hex_driver u_ledhex (
        .clk(CLOCK_50), .rst_n(rst_n),
        .ledr_valid(ledr_valid), .ledr_we(bus_we), .ledr_wdata(bus_wdata), .ledr_ready(ledr_ready), .ledr_rdata(ledr_rdata),
        .hex_valid(hex_valid), .hex_we(bus_we), .hex_wdata(bus_wdata), .hex_ready(hex_ready), .hex_rdata(hex_rdata),
        .ledr_out(ledr_val), .hex_out(hex_val)
    );
    
    assign LEDR = ledr_val;
    
    // Decodificadores para HEX (usando los pines del Sprint 1/2)
    bcd2seven_seg_decoder u_h0 (.bcd_in(hex_val[3:0]),   .seven_seg_out(HEX0));
    bcd2seven_seg_decoder u_h1 (.bcd_in(hex_val[7:4]),   .seven_seg_out(HEX1));
    bcd2seven_seg_decoder u_h2 (.bcd_in(hex_val[11:8]),  .seven_seg_out(HEX2));
    bcd2seven_seg_decoder u_h3 (.bcd_in(hex_val[15:12]), .seven_seg_out(HEX3));
    bcd2seven_seg_decoder u_h4 (.bcd_in(hex_val[19:16]), .seven_seg_out(HEX4));
    bcd2seven_seg_decoder u_h5 (.bcd_in(hex_val[23:20]), .seven_seg_out(HEX5));

    // ==========================================
    // Custom Logic (Procesamiento)
    // ==========================================
    logic [31:0] alu_a, alu_b, alu_res;
    alu_op_t     alu_op;
    flags_t      alu_flags;

    alu #(.WIDTH(32)) u_alu (
        .src_a(alu_a), .src_b(alu_b), .op(alu_op), .result(alu_res), .flags(alu_flags)
    );

    hw_timer u_timer (
        .clk(CLOCK_50), .rst_n(rst_n),
        .start(start), .soft_reset(soft_reset), .busy(fsm_busy), .timer_limit(timer_limit),
        .count(), .timeout(timeout_raw)
    );

    assign fsm_block = timeout_raw; // Bloqueo del arbiter por timeout

    custom_logic u_custom (
        .clk(CLOCK_50), .rst_n(rst_n),
        .start(start), .soft_reset(soft_reset), .threshold(threshold), .timeout(timeout_raw),
        .busy(fsm_busy), .done(fsm_done),
        .addr(fsm_bus_addr), .wdata(fsm_bus_wdata), .we(fsm_bus_we), .valid(fsm_bus_valid),
        .ready(fsm_bus_ready), .rdata(fsm_bus_rdata),
        .rs1_idx(rf_rs1_idx), .rs2_idx(rf_rs2_idx), .rs1_data(rf_rs1_data), .rs2_data(rf_rs2_data),
        .reg_waddr(rf_waddr), .reg_wdata(rf_wdata), .reg_we(rf_we),
        .alu_src_a(alu_a), .alu_src_b(alu_b), .alu_op(alu_op),
        .alu_result(alu_res), .alu_flags(alu_flags)
    );

endmodule