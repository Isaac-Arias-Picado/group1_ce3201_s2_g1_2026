`timescale 1ns / 1ps

module tb_hw_timer;

    logic        clk;
    logic        rst_n;
    logic        start;
    logic        soft_reset;
    logic        busy;
    logic [31:0] timer_limit;
    logic [31:0] count;
    logic        timeout;

    int errors;
    int tests_run;

    hw_timer dut (
        .clk         (clk),
        .rst_n       (rst_n),
        .start       (start),
        .soft_reset  (soft_reset),
        .busy        (busy),
        .timer_limit (timer_limit),
        .count       (count),
        .timeout     (timeout)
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
            $display("FAIL: %s - esperado %0d, obtenido %0d", name, expected, actual);
        end else begin
            $display("PASS: %s", name);
        end
    endtask

    task automatic clear_and_wait(input int n);
        start = 0; soft_reset = 0;
        repeat (n) @(posedge clk);
    endtask

    initial begin
        clk = 0;
        rst_n = 0;
        start = 0;
        soft_reset = 0;
        busy = 0;
        timer_limit = 32'd0;
        errors = 0;
        tests_run = 0;

        repeat (3) @(posedge clk);
        rst_n = 1;
        @(posedge clk);

        // Test 1: Reset
        check32("reset_count", 32'd0, count);
        check("reset_timeout",  1'b0, timeout);

        // Test 2: Cuenta con busy
        timer_limit = 32'd100;
        busy = 1;
        repeat (5) @(posedge clk);
        #1;
        check32("count_after_5", 32'd5, count);
        check("count_no_timeout", 1'b0, timeout);

        // Test 3: Expiración de TIMER_LIMIT
        timer_limit = 32'd5;
        clear_and_wait(2);
        busy = 1;
        repeat (6) @(posedge clk);
        #1;
        check("timeout_after_limit", 1'b1, timeout);

        // Test 4: Sticky aunque busy caiga
        busy = 0;
        repeat (3) @(posedge clk);
        #1;
        check("timeout_sticky", 1'b1, timeout);

        // Test 5: start limpia count y timeout
        start = 1;
        @(posedge clk);
        start = 0;
        @(posedge clk);
        #1;
        check("start_clears_timeout", 1'b0, timeout);
        check32("start_clears_count", 32'd0, count);

        // Test 6: soft_reset limpia count y timeout
        busy = 1;
        timer_limit = 32'd3;
        repeat (5) @(posedge clk);
        #1;
        check("pre_soft_reset_timeout", 1'b1, timeout);
        busy = 0;
        soft_reset = 1;
        @(posedge clk);
        soft_reset = 0;
        @(posedge clk);
        #1;
        check("soft_reset_clears_timeout", 1'b0, timeout);
        check32("soft_reset_clears_count", 32'd0, count);

        $display("==================================================");
        $display("Tests: %0d, Errors: %0d", tests_run, errors);
        if (errors == 0) begin
            $display("ALL_TESTS_PASSED");
        end
        $display("==================================================");
        $finish;
    end

endmodule