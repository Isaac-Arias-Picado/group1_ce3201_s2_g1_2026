module tb_step;
    logic        clk_50 = 1'b0;
    logic        rst_n = 1'b0;
    logic        mode_step = 1'b0;
    logic        step_n = 1'b1;
    logic        cpu_clk;
    logic        cpu_ce;

    logic [31:0] vjtag_addr = 32'd0;
    logic [31:0] vjtag_wdata = 32'd0;
    logic        vjtag_we = 1'b0;
    logic        vjtag_valid = 1'b0;
    logic        vjtag_ready;
    logic [31:0] vjtag_rdata;

    logic        illegal_instruction;
    logic [31:0] status_reg;
    logic [31:0] hex_out;
    logic [9:0]  ledr_out;
    logic        done_flag;
    logic        busy_flag;
    logic [31:0] dbg_pc;
    logic [3:0]  dbg_state;

    logic [31:0] pc_obs;

    logic [7:0]  hist_rd_addr = 8'd0;
    logic [31:0] hist_rd_data;

    step_clock u_step (
        .clk_50(clk_50),
        .rst_n(rst_n),
        .mode_step(mode_step),
        .step_n(step_n),
        .cpu_clk(cpu_clk),
        .cpu_ce(cpu_ce)
    );

    system_top #(
        .IMEM_INIT("../../../firmware/firmware_pure.hex"),
        .IMG_IN_INIT("../e2e/img_reduced.hex")
    ) u_sys (
        .clk(clk_50),
        .rst_n(rst_n),
        .cpu_clk(cpu_clk),
        .cpu_ce(cpu_ce),
        .vjtag_addr(vjtag_addr),
        .vjtag_wdata(vjtag_wdata),
        .vjtag_we(vjtag_we),
        .vjtag_valid(vjtag_valid),
        .vjtag_ready(vjtag_ready),
        .vjtag_rdata(vjtag_rdata),
        .stall_inject(1'b0),
        .illegal_instruction(illegal_instruction),
        .status_reg(status_reg),
        .hex_out(hex_out),
        .ledr_out(ledr_out),
        .done_flag(done_flag),
        .busy_flag(busy_flag),
        .dbg_pc(dbg_pc),
        .dbg_state(dbg_state)
    );

    always_comb begin
        pc_obs = u_sys.u_cpu.u_datapath.pc_reg;
        hist_rd_data = u_sys.u_hist.mem[hist_rd_addr];
    end
endmodule
