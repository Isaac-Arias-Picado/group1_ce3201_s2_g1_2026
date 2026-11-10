`timescale 1ns/1ps

module tb_smoke;
    logic        clk = 0;
    logic        rst_n = 0;

    logic [31:0] vjtag_addr  = '0;
    logic [31:0] vjtag_wdata = '0;
    logic        vjtag_we    = 0;
    logic        vjtag_valid = 0;
    logic        vjtag_ready;
    logic [31:0] vjtag_rdata;

    logic        stall_inject = 0;

    logic        illegal_instruction;
    logic [31:0] status_reg, hex_out;
    logic        done_flag, busy_flag;

    always #5 clk = ~clk;

    system_top #(
        .IMEM_INIT  ("/workspaces/group1_ce3201_s2_g1_2026/sprint4/firmware/firmware_pure.hex"),
        .IMG_IN_INIT("")
    ) dut (
        .clk(clk), .rst_n(rst_n),
        .vjtag_addr(vjtag_addr), .vjtag_wdata(vjtag_wdata),
        .vjtag_we(vjtag_we), .vjtag_valid(vjtag_valid),
        .vjtag_ready(vjtag_ready), .vjtag_rdata(vjtag_rdata),
        .stall_inject(stall_inject),
        .illegal_instruction(illegal_instruction),
        .status_reg(status_reg), .hex_out(hex_out),
        .done_flag(done_flag), .busy_flag(busy_flag)
    );

    task host_write(input [31:0] addr, input [31:0] data);
        begin
            @(posedge clk);
            vjtag_addr  <= addr;
            vjtag_wdata <= data;
            vjtag_we    <= 1'b1;
            vjtag_valid <= 1'b1;
            @(posedge clk);
            while (!vjtag_ready) @(posedge clk);
            vjtag_valid <= 1'b0;
            vjtag_we    <= 1'b0;
            @(posedge clk);
        end
    endtask

    always @(posedge clk) begin
        if (dut.bus_valid && dut.bus_ready && (dut.bus_addr >= 32'h40000)) begin
            $display("[%0t] BUS: mgr=%0d addr=0x%08h we=%b wdata=0x%08h rdata=0x%08h",
                $time, dut.bus_mgr_id, dut.bus_addr, dut.bus_we,
                dut.bus_wdata, dut.bus_rdata);
        end
    end

    integer cycles;

    initial begin
        $dumpfile("tb_smoke.vcd");
        $dumpvars(0, tb_smoke);

        // Reset
        repeat (10) @(posedge clk);
        rst_n <= 1;

        // Configurar sistema
        host_write(32'h50010, 32'd0);
        host_write(32'h5000C, 32'd128);
        host_write(32'h50008, 32'd50000);
        host_write(32'h50000, 32'd1);

        // Esperar done
        cycles = 0;
        while (!done_flag && cycles < 100000) begin
            @(posedge clk);
            cycles = cycles + 1;
        end

        $display("─────────────────────────────");
        $display("cycles         = %0d", cycles);
        $display("done_flag      = %b", done_flag);
        $display("busy_flag      = %b", busy_flag);
        $display("status_reg     = 0x%08h", status_reg);
        $display("illegal_instr  = %b", illegal_instruction);
        $display("hex_out        = 0x%08h", hex_out);
        $display("─────────────────────────────");

        $display("───────── REGISTROS DE CONTROL ─────────");
        $display("img_size_reg   = 0x%08h (esperado 0)",    dut.u_cregs.img_size_reg);
        $display("threshold_reg  = 0x%08h (esperado 128)",  dut.u_cregs.threshold_reg);
        $display("timer_limit    = 0x%08h (esperado 50000)", dut.u_cregs.timer_limit_reg);
        $display("done_sticky    = %b", dut.u_cregs.done_sticky);
        $display("cpu_run        = %b", dut.cpu_run);

        $display("───────── ESTADO DEL CPU ─────────");
        $display("PC actual      = 0x%08h", dut.u_cpu.u_datapath.pc_reg);
        $display("IR actual      = 0x%08h", dut.u_cpu.u_datapath.ir_reg);

        $display("───────── MEMORIAS ─────────");
        $display("IMEM[0..3] = 0x%08h 0x%08h 0x%08h 0x%08h",
            dut.u_imem.mem[0],  dut.u_imem.mem[1],
            dut.u_imem.mem[2],  dut.u_imem.mem[3]);
        $display("HIST[0..3] = 0x%08h 0x%08h 0x%08h 0x%08h",
            dut.u_hist.mem[0], dut.u_hist.mem[1],
            dut.u_hist.mem[2], dut.u_hist.mem[3]);
        $display("─────────────────────────────");

        if (done_flag)
            $display("SMOKE PASS");
        else
            $display("SMOKE FAIL");

        $finish;
    end
endmodule   