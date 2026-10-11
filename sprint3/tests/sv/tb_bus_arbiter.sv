`timescale 1ns / 1ps

module tb_bus_arbiter;

    logic        clk;
    logic        rst_n;

    logic [31:0] vjtag_addr, vjtag_wdata, vjtag_rdata;
    logic        vjtag_we, vjtag_valid, vjtag_ready;

    logic [31:0] fsm_addr, fsm_wdata, fsm_rdata;
    logic        fsm_we, fsm_valid, fsm_block, fsm_ready;

    logic [31:0] bus_addr, bus_wdata, bus_rdata;
    logic        bus_we, bus_valid, bus_ready;

    int errors;
    int tests_run;

    bus_arbiter dut (
        .clk         (clk),
        .rst_n       (rst_n),
        .vjtag_addr  (vjtag_addr),
        .vjtag_wdata (vjtag_wdata),
        .vjtag_we    (vjtag_we),
        .vjtag_valid (vjtag_valid),
        .vjtag_ready (vjtag_ready),
        .vjtag_rdata (vjtag_rdata),
        .fsm_addr    (fsm_addr),
        .fsm_wdata   (fsm_wdata),
        .fsm_we      (fsm_we),
        .fsm_valid   (fsm_valid),
        .fsm_block   (fsm_block),
        .fsm_ready   (fsm_ready),
        .fsm_rdata   (fsm_rdata),
        .bus_addr    (bus_addr),
        .bus_wdata   (bus_wdata),
        .bus_we      (bus_we),
        .bus_valid   (bus_valid),
        .bus_ready   (bus_ready),
        .bus_rdata   (bus_rdata)
    );

    always #10 clk = ~clk;

    task automatic check(input string name, input logic expected, input logic actual);
        tests_run = tests_run + 1;
        if (actual !== expected) begin
            errors = errors + 1;
            $display("FAIL: %s - esperado %b, obtenido %b", name, expected, actual);
        end else begin
            $display("PASS: %s", name);
        end
    endtask

    task automatic check32(input string name, input logic [31:0] expected, input logic [31:0] actual);
        tests_run = tests_run + 1;
        if (actual !== expected) begin
            errors = errors + 1;
            $display("FAIL: %s - esperado %h, obtenido %h", name, expected, actual);
        end else begin
            $display("PASS: %s", name);
        end
    endtask

    initial begin
        clk = 0;
        rst_n = 0;
        vjtag_valid = 0; vjtag_we = 0; vjtag_addr = 0; vjtag_wdata = 0;
        fsm_valid = 0;   fsm_we = 0;   fsm_addr = 0;   fsm_wdata = 0;
        fsm_block = 0;
        bus_ready = 1;
        bus_rdata = 0;
        errors = 0;
        tests_run = 0;

        repeat (3) @(posedge clk);
        rst_n = 1;
        @(posedge clk);

        // Test 1: vJTAG solo
        vjtag_valid = 1;
        vjtag_addr  = 32'h100;
        vjtag_wdata = 32'hAA;
        vjtag_we    = 1;
        #1;
        check("vJTAG_alone_ready",    1'b1, vjtag_ready);
        check("vJTAG_alone_bus_valid",1'b1, bus_valid);
        check32("vJTAG_alone_bus_addr", 32'h100, bus_addr);
        check32("vJTAG_alone_bus_wdata",32'hAA,  bus_wdata);
        check("vJTAG_alone_bus_we",   1'b1, bus_we);
        check("vJTAG_alone_fsm_ready",1'b0, fsm_ready);
        @(posedge clk);

        // Test 2: FSM solo
        vjtag_valid = 0;
        fsm_valid   = 1;
        fsm_addr    = 32'h200;
        fsm_wdata   = 32'hBB;
        fsm_we      = 0;
        #1;
        check("FSM_alone_ready",      1'b1, fsm_ready);
        check("FSM_alone_bus_valid",  1'b1, bus_valid);
        check32("FSM_alone_bus_addr", 32'h200, bus_addr);
        check("FSM_alone_vjtag_ready",1'b0, vjtag_ready);
        @(posedge clk);

        // Test 3: Prioridad fija vJTAG
        vjtag_valid = 1;
        vjtag_addr  = 32'h111;
        fsm_valid   = 1;
        fsm_addr    = 32'h222;
        #1;
        check("priority_vjtag_wins",  1'b1, vjtag_ready);
        check("priority_fsm_blocked", 1'b0, fsm_ready);
        check32("priority_bus_addr",  32'h111, bus_addr);
        @(posedge clk);

        // Test 4: Backpressure
        bus_ready = 0;
        #1;
        check("backpressure_vjtag_ready", 1'b0, vjtag_ready);
        check("backpressure_fsm_ready",   1'b0, fsm_ready);
        bus_ready = 1;
        @(posedge clk);

        // Test 5: fsm_block (timeout) bloquea FSM
        vjtag_valid = 0;
        fsm_valid   = 1;
        fsm_addr    = 32'h300;
        fsm_block   = 1;
        #1;
        check("fsm_block_fsm_ready",  1'b0, fsm_ready);
        check("fsm_block_bus_valid",  1'b0, bus_valid);
        vjtag_valid = 1;
        vjtag_addr  = 32'h400;
        #1;
        check("fsm_block_vjtag_ok",   1'b1, vjtag_ready);
        check32("fsm_block_bus_addr", 32'h400, bus_addr);
        fsm_block   = 0;
        @(posedge clk);

        // Test 6: fsm_locked impide que vJTAG se cuele
        vjtag_valid = 0;
        fsm_valid   = 1;
        fsm_addr    = 32'h500;
        bus_ready   = 0;
        @(posedge clk);
        vjtag_valid = 1;
        vjtag_addr  = 32'h600;
        #1;
        check("fsm_locked_vjtag_ready", 1'b0, vjtag_ready);
        check32("fsm_locked_bus_addr",  32'h500, bus_addr);
        bus_ready = 1;
        @(posedge clk);
        fsm_valid = 0;
        #1;
        check("after_unlock_vjtag_ok",  1'b1, vjtag_ready);
        @(posedge clk);

        $display("==================================================");
        $display("Tests: %0d, Errors: %0d", tests_run, errors);
        if (errors == 0) begin
            $display("ALL_TESTS_PASSED");
        end
        $display("==================================================");
        $finish;
    end

endmodule