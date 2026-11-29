module tb_top;
    logic clk = 0;
    logic rst_n = 0;

    // Host (vJTAG)
    logic [31:0] vjtag_addr  = 0;
    logic [31:0] vjtag_wdata = 0;
    logic        vjtag_we    = 0;
    logic        vjtag_valid = 0;
    logic        vjtag_ready;
    logic [31:0] vjtag_rdata;

    // Stall injection (AC 11)
    logic        stall_inject = 0;

    // Debug
    logic        illegal_instruction;
    logic [31:0] status_reg, hex_out;
    logic [9:0]  ledr_out;
    logic        done_flag, busy_flag;
    logic [31:0] dbg_pc;
    logic [3:0]  dbg_state;

    // Memory read accessors (driven by cocotb)
    logic [7:0]  hist_rd_addr    = 0;
    logic [31:0] hist_rd_data;
    logic [13:0] img_out_rd_addr = 0;
    logic [31:0] img_out_rd_data;
    logic [13:0] img_in_rd_addr  = 0;
    logic [31:0] img_in_rd_data;

    system_top #(
        .IMEM_INIT  ("../../../firmware/firmware_pure.hex"),
        .IMG_IN_INIT("img_reduced.hex")
    ) dut_inst (
        .clk(clk), .rst_n(rst_n),
        .cpu_clk(clk), .cpu_ce(1'b1),
        .vjtag_addr(vjtag_addr), .vjtag_wdata(vjtag_wdata),
        .vjtag_we(vjtag_we), .vjtag_valid(vjtag_valid),
        .vjtag_ready(vjtag_ready), .vjtag_rdata(vjtag_rdata),
        .stall_inject(stall_inject),
        .illegal_instruction(illegal_instruction),
        .status_reg(status_reg), .hex_out(hex_out), .ledr_out(ledr_out),
        .done_flag(done_flag), .busy_flag(busy_flag),
        .dbg_pc(dbg_pc), .dbg_state(dbg_state)
    );

    // Combinational read of the three memories
    always_comb begin
        hist_rd_data    = dut_inst.u_hist.mem[hist_rd_addr];
        img_out_rd_data = dut_inst.u_img_out.mem[img_out_rd_addr];
        img_in_rd_data  = dut_inst.u_img_in.mem[img_in_rd_addr];
    end
endmodule