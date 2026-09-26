`timescale 1ns / 1ps

module tb_top_level;

    logic       CLOCK_50;
    logic [9:0] SW;
    logic [3:0] KEY;
    logic [6:0] HEX0;
    logic [6:0] HEX1;
    logic [6:0] HEX2;
    logic [6:0] HEX3;
    logic [6:0] HEX4;
    logic [6:0] HEX5;
    logic [9:0] LEDR;

    int errors;
    int tests_run;

    localparam logic [1:0] MENU_LOAD   = 2'b00;
    localparam logic [1:0] MENU_REGS   = 2'b01;
    localparam logic [1:0] MENU_OPCODE = 2'b10;
    localparam logic [1:0] MENU_EXEC   = 2'b11;

    localparam logic [2:0] OP_ADD = 3'b000;
    localparam logic [2:0] OP_SUB = 3'b001;

    top_level dut (
        .CLOCK_50 (CLOCK_50),
        .SW       (SW),
        .KEY      (KEY),
        .HEX0     (HEX0),
        .HEX1     (HEX1),
        .HEX2     (HEX2),
        .HEX3     (HEX3),
        .HEX4     (HEX4),
        .HEX5     (HEX5),
        .LEDR     (LEDR)
    );

    initial begin
        CLOCK_50 = 1'b0;
        forever #10 CLOCK_50 = ~CLOCK_50;
    end

    task automatic wait_cycles(input int n);
        repeat (n) @(posedge CLOCK_50);
    endtask

    task automatic set_sw(input logic [9:0] value);
        @(negedge CLOCK_50);
        SW = value;
    endtask

    task automatic press_key(input int idx);
        wait_cycles(3);
        @(negedge CLOCK_50);
        KEY[idx] = 1'b0;
        wait_cycles(4);
        @(negedge CLOCK_50);
        KEY[idx] = 1'b1;
        wait_cycles(4);
    endtask

    task automatic select_regs(input logic [1:0] rd, input logic [1:0] rs1, input logic [1:0] rs2);
        set_sw({2'b00, MENU_REGS, rd, rs1, rs2});
        press_key(2);
    endtask

    task automatic select_opcode(input logic [2:0] op);
        set_sw({2'b00, MENU_OPCODE, 3'b000, op});
        press_key(2);
    endtask

    task automatic load_word(input logic [15:0] value);
        for (int i = 3; i >= 0; i--) begin
            set_sw({2'b00, MENU_LOAD, 2'b00, value[i*4 +: 4]});
            press_key(2);
        end
    endtask

    task automatic enter_exec_step_mode();
        @(negedge CLOCK_50);
        KEY[3] = 1'b0;
        wait_cycles(4);
        set_sw({2'b00, MENU_EXEC, 6'b000000});
        wait_cycles(3);
    endtask

    task automatic leave_exec();
        set_sw({2'b00, MENU_REGS, 6'b000000});
        wait_cycles(3);
        @(negedge CLOCK_50);
        KEY[3] = 1'b1;
        wait_cycles(4);
    endtask

    task automatic check(input string name, input logic [15:0] expected, input logic [15:0] actual);
        tests_run = tests_run + 1;
        if (actual !== expected) begin
            errors = errors + 1;
            $display("FAIL: %s - esperado %0d, obtenido %0d", name, $signed(expected), $signed(actual));
        end
        else begin
            $display("PASS: %s (%0d)", name, $signed(actual));
        end
    endtask

    initial begin
        errors = 0;
        tests_run = 0;
        SW = 10'b0;
        KEY = 4'b1111;

        wait_cycles(2);
        @(negedge CLOCK_50);
        KEY[0] = 1'b0;
        wait_cycles(5);
        @(negedge CLOCK_50);
        KEY[0] = 1'b1;
        wait_cycles(6);

        $display("== Escenario 1: ADD 5 + 3, modo paso a paso ==");
        select_regs(2'b01, 2'b00, 2'b00);
        load_word(16'd5);
        select_regs(2'b10, 2'b00, 2'b00);
        load_word(16'd3);
        select_regs(2'b11, 2'b01, 2'b10);
        select_opcode(OP_ADD);
        enter_exec_step_mode();
        check("FSM en IDLE al entrar al menu", 16'd0, {14'b0, LEDR[3:2]});
        press_key(1);
        check("FSM en COMPUTE", 16'd1, {14'b0, LEDR[3:2]});
        check("Display congelado en COMPUTE", 16'd0, dut.display_value);
        press_key(1);
        check("FSM en WRITE", 16'd2, {14'b0, LEDR[3:2]});
        check("Display actualizado tras WRITE", 16'd8, dut.display_value);
        check("x3 = 8", 16'd8, dut.u_register_bank.x3_out);
        press_key(1);
        check("FSM en DONE", 16'd3, {14'b0, LEDR[3:2]});
        wait_cycles(20);
        check("Sin pulso de KEY1 la FSM no avanza", 16'd3, {14'b0, LEDR[3:2]});
        leave_exec();

        $display("== Escenario 2: SUB 3 - 5 = -2 ==");
        select_regs(2'b01, 2'b00, 2'b00);
        load_word(16'd3);
        select_regs(2'b10, 2'b00, 2'b00);
        load_word(16'd5);
        select_regs(2'b11, 2'b01, 2'b10);
        select_opcode(OP_SUB);
        enter_exec_step_mode();
        press_key(1);
        check("Display retiene el resultado anterior", 16'd8, dut.display_value);
        press_key(1);
        check("Resultado -2", 16'hFFFE, dut.display_value);
        check("sign_bit = 1", 16'd1, {15'b0, dut.sign_bit});
        check("magnitude = 2", 16'd2, dut.magnitude);
        leave_exec();

        $display("== Escenario 3: proteccion de x0 ==");
        select_regs(2'b00, 2'b00, 2'b00);
        load_word(16'h1234);
        select_regs(2'b11, 2'b00, 2'b00);
        select_opcode(OP_ADD);
        enter_exec_step_mode();
        press_key(1);
        press_key(1);
        check("x0 + x0 = 0 (x0 nunca se escribio)", 16'd0, dut.display_value);
        check("x3 sobrescrito con 0", 16'd0, dut.u_register_bank.x3_out);
        leave_exec();

        $display("==================================================");
        $display("Tests: %0d, Errors: %0d", tests_run, errors);
        if (errors == 0) begin
            $display("ALL_TESTS_PASSED");
        end
        $display("==================================================");
        $finish;
    end

endmodule