`timescale 1ns / 1ps

module tb_custom_logic
    import alu_types_pkg::*;
();

    logic        clk;
    logic        rst_n;
    logic        start;
    logic        soft_reset;
    logic [31:0] threshold;
    logic        timeout;
    logic        busy;
    logic        done;

    logic [31:0] addr;
    logic [31:0] wdata;
    logic        we;
    logic        valid;
    logic        ready;
    logic [31:0] rdata;

    logic [4:0]  rs1_idx, rs2_idx;
    logic [31:0] rs1_data, rs2_data;
    logic [4:0]  reg_waddr;
    logic [31:0] reg_wdata;
    logic        reg_we;

    logic [31:0] alu_src_a, alu_src_b;
    alu_op_t     alu_op;
    logic [31:0] alu_result;
    flags_t      alu_flags;

    int errors;
    int tests_run;

    // ============ DUT ============
    custom_logic dut (
        .clk        (clk),
        .rst_n      (rst_n),
        .start      (start),
        .soft_reset (soft_reset),
        .threshold  (threshold),
        .timeout    (timeout),
        .busy       (busy),
        .done       (done),
        .addr       (addr),
        .wdata      (wdata),
        .we         (we),
        .valid      (valid),
        .ready      (ready),
        .rdata      (rdata),
        .rs1_idx    (rs1_idx),
        .rs2_idx    (rs2_idx),
        .rs1_data   (rs1_data),
        .rs2_data   (rs2_data),
        .reg_waddr  (reg_waddr),
        .reg_wdata  (reg_wdata),
        .reg_we     (reg_we),
        .alu_src_a  (alu_src_a),
        .alu_src_b  (alu_src_b),
        .alu_op     (alu_op),
        .alu_result (alu_result),
        .alu_flags  (alu_flags)
    );

    // ============ ALU ============
    alu #(.WIDTH(32)) u_alu (
        .src_a  (alu_src_a),
        .src_b  (alu_src_b),
        .op     (alu_op),
        .result (alu_result),
        .flags  (alu_flags)
    );

    // ============ Modelo del regfile ============
    logic [31:0] rf [0:5];

    always_comb begin
        rs1_data = rf[rs1_idx];
        rs2_data = rf[rs2_idx];
    end

    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            rf[0] <= 32'd0;
            rf[1] <= 32'h00000000;
            rf[2] <= 32'h00000000;
            rf[3] <= 32'd0;
            rf[4] <= 32'd0;
            rf[5] <= 32'd0;
        end
        else if (reg_we && (reg_waddr != 5'd0)) begin
            rf[reg_waddr] <= reg_wdata;
        end
    end

    // ============ Modelo de RAM ============
    logic [31:0] mem_in  [0:255];
    logic [31:0] mem_out [0:255];

    always_ff @(posedge clk) begin
        if (valid && we && (addr[31:8] == 24'd0)) begin
            mem_out[addr[9:2]] <= wdata;
        end
    end

    always_comb begin
        ready = valid;
        rdata = mem_in[addr[9:2]];
    end

    // ============ Clock ============
    always #10 clk = ~clk;

    // ============ Tasks ============
    task automatic check(string name, logic expected, logic actual);
        tests_run = tests_run + 1;
        if (actual !== expected) begin
            errors = errors + 1;
            $display("FAIL: %s - esperado %b, obtenido %b", name, expected, actual);
        end else begin
            $display("PASS: %s", name);
        end
    endtask

    task automatic check32(string name, logic [31:0] expected, logic [31:0] actual);
        tests_run = tests_run + 1;
        if (actual !== expected) begin
            errors = errors + 1;
            $display("FAIL: %s - esperado %0d, obtenido %0d", name, expected, actual);
        end else begin
            $display("PASS: %s", name);
        end
    endtask

    task automatic wait_cycles(input int n);
        repeat (n) @(posedge clk);
    endtask

    // ============ Test ============
    initial begin
        clk = 0;
        rst_n = 0;
        start = 0;
        soft_reset = 0;
        threshold = 32'd128;
        timeout = 0;

        mem_in[0] = 32'd200;
        mem_in[1] = 32'd50;
        mem_in[2] = 32'd128;
        mem_in[3] = 32'd127;

        wait_cycles(3);
        rst_n = 1;
        wait_cycles(2);

        // ---- Test 1: Idle ----
        check("idle_busy",  1'b0, busy);
        check("idle_done",  1'b0, done);
        check("idle_valid", 1'b0, valid);

        // ---- Ciclo 0: LATCH ----
        start = 1;
        @(posedge clk);
        start = 0;
        #1;
        check("latch_reg_we",     1'b1, reg_we);
        check32("latch_waddr_x4", 5'd4, reg_waddr);
        check32("latch_wdata_th", 32'd128, reg_wdata);

        // ---- Ciclo 1: READ_REQ ----
        @(posedge clk);
        #1;
        check("read_req_we",    1'b0, we);
        check("read_req_valid", 1'b1, valid);
        check("read_req_reg_we", 1'b0, reg_we);

        // ---- Ciclo 2: READ_WAIT ----
        @(posedge clk);
        #1;
        check("read_wait_we",    1'b0, we);
        check("read_wait_valid", 1'b1, valid);

        // ---- Ciclo 3: WRITE_PIX ----
        @(posedge clk);
        #1;
        check("write_pix_reg_we",     1'b1, reg_we);
        check32("write_pix_waddr_x3", 5'd3, reg_waddr);
        check32("write_pix_wdata",    32'd200, reg_wdata);

        // ---- Ciclo 4: ALU ----
        @(posedge clk);
        #1;
        // En ALU se captura alu_negative_reg. Nada externo que chequear.

        // ---- Ciclo 5: WRITE_REQ ----
        @(posedge clk);
        #1;
        check("write_req_we",      1'b1, we);
        check("write_req_valid",   1'b1, valid);
        check32("write_req_wdata", 32'd255, wdata);
        check32("write_req_addr",  32'd0, addr);

        // ---- Ciclo 6: WRITE_WAIT ----
        @(posedge clk);
        #1;
        check("write_wait_we",    1'b1, we);
        check("write_wait_valid", 1'b1, valid);

        // ---- Ciclo 7: READ_REQ del siguiente píxel ----
        @(posedge clk);
        #1;
        // Verificar que se escribió en mem_out[0]
        check32("mem_out_0", 32'd255, mem_out[0]);

        // ---- Píxel 1 (50 → 0) ----
        // Esperar el resto del ciclo (ya estamos en READ_REQ, faltan 5 ciclos)
        wait_cycles(5);
        #1;
        check32("mem_out_1", 32'd0, mem_out[1]);

        // ---- Píxel 2 (128 → 255) ----
        wait_cycles(6);
        #1;
        check32("mem_out_2", 32'd255, mem_out[2]);

        // ---- Píxel 3 (127 → 0) ----
        wait_cycles(6);
        #1;
        check32("mem_out_3", 32'd0, mem_out[3]);

        // ---- Test: timeout aborta ----
        soft_reset = 1;
        @(posedge clk);
        soft_reset = 0;
        wait_cycles(2);

        start = 1;
        @(posedge clk);
        start = 0;
        wait_cycles(3);
        timeout = 1;
        #1;
        check("timeout_busy_low", 1'b0, busy);

        timeout = 0;
        wait_cycles(3);

        $display("==================================================");
        $display("Tests: %0d, Errors: %0d", tests_run, errors);
        if (errors == 0) begin
            $display("ALL_TESTS_PASSED");
        end
        $display("==================================================");
        $finish;
    end

endmodule