`timescale 1ns / 1ps

// Testbench de sistema para Questa: system_top completo ejecutando firmware_pure.hex.
// Cubre los escenarios de interacción que no se ven en las pruebas unitarias:
// colisiones host/CPU en el bus, protección de memoria durante la ejecución,
// stalls en ambos buses del CPU y reinicio con start.

module tb_system_top;

    localparam int    NPIX      = 256;
    localparam string FW_FILE   = "../../firmware/firmware_pure.hex";
    localparam int    MAX_WAIT  = 500_000;
    localparam [31:0] IMEM_BASE = 32'h0000_0000;
    localparam [31:0] IN_BASE   = 32'h0001_0000;
    localparam [31:0] OUT_BASE  = 32'h0002_0000;
    localparam [31:0] HIST_BASE = 32'h0003_0000;
    localparam [31:0] CTRL      = 32'h0005_0000;
    localparam [31:0] STATUS    = 32'h0005_0004;
    localparam [31:0] THRESHOLD = 32'h0005_000C;
    localparam [31:0] IMG_SIZE  = 32'h0005_0010;

    logic        clk;
    logic        rst_n;
    logic [31:0] vjtag_addr;
    logic [31:0] vjtag_wdata;
    logic        vjtag_we;
    logic        vjtag_valid;
    logic        vjtag_ready;
    logic [31:0] vjtag_rdata;
    logic        stall_inject;
    logic        illegal_instruction;
    logic [31:0] status_reg;
    logic [31:0] hex_out;
    logic [9:0]  ledr_out;
    logic        done_flag;
    logic        busy_flag;
    logic [31:0] dbg_pc;
    logic [3:0]  dbg_state;

    int          tests_run;
    int          errors;
    logic        illegal_seen;
    logic [7:0]  pixels [NPIX];
    logic [31:0] first_instr;

    system_top #(
        .IMEM_INIT(FW_FILE)
    ) dut (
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

    always #10 clk = ~clk;

    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n)                   illegal_seen <= 1'b0;
        else if (illegal_instruction) illegal_seen <= 1'b1;
    end

    // ---------------- Utilidades ----------------
    task automatic check32(input string name, input logic [31:0] expected,
                           input logic [31:0] actual);
        tests_run = tests_run + 1;
        if (actual !== expected) begin
            errors = errors + 1;
            $display("FAIL: %s - esperado 0x%08h, obtenido 0x%08h", name, expected, actual);
        end else begin
            $display("PASS: %s", name);
        end
    endtask

    // Transacción del host: valid se sube en el flanco de bajada y la transacción
    // termina en el flanco de subida en que ready = 1.
    task automatic host_write(input logic [31:0] addr, input logic [31:0] data);
        @(negedge clk);
        vjtag_addr  = addr;
        vjtag_wdata = data;
        vjtag_we    = 1'b1;
        vjtag_valid = 1'b1;
        @(posedge clk);
        while (!vjtag_ready) @(posedge clk);
        @(negedge clk);
        vjtag_valid = 1'b0;
        vjtag_we    = 1'b0;
    endtask

    task automatic host_read(input logic [31:0] addr, output logic [31:0] data);
        @(negedge clk);
        vjtag_addr  = addr;
        vjtag_we    = 1'b0;
        vjtag_valid = 1'b1;
        @(posedge clk);
        while (!vjtag_ready) @(posedge clk);
        data = vjtag_rdata;
        @(negedge clk);
        vjtag_valid = 1'b0;
    endtask

    // El host consulta STATUS mientras el CPU corre: cada lectura compite por el bus.
    task automatic wait_done_polling(output int polls, output logic ok);
        logic [31:0] st;
        int          cycles;
        polls  = 0;
        ok     = 1'b0;
        cycles = 0;
        while (!ok && cycles < MAX_WAIT) begin
            host_read(STATUS, st);
            polls  = polls + 1;
            cycles = cycles + 4;
            ok     = st[1];
        end
    endtask

    task automatic run_and_check(input string tag, input logic [31:0] th);
        int          polls;
        logic        ok;
        logic [31:0] rd;
        int          hist_ref [256];
        int          bad_hist;
        int          bad_out;

        host_write(THRESHOLD, th);
        host_write(CTRL, 32'h1);
        host_read(STATUS, rd);
        check32({tag, "_status_tras_start"}, 32'h1, rd);

        // Escritura del host a IMEM con el CPU corriendo: debe ignorarse
        host_write(IMEM_BASE, 32'hDEAD_BEEF);

        wait_done_polling(polls, ok);
        $display("INFO: %s terminó tras %0d lecturas de STATUS por el host", tag, polls);
        check32({tag, "_done"}, 32'h1, {31'b0, ok});

        host_read(STATUS, rd);
        check32({tag, "_status_final"}, 32'h2, rd);

        foreach (hist_ref[v]) hist_ref[v] = 0;
        foreach (pixels[i]) hist_ref[pixels[i]] = hist_ref[pixels[i]] + 1;

        bad_hist = 0;
        for (int v = 0; v < 256; v++) begin
            host_read(HIST_BASE + 32'(v * 4), rd);
            if (rd !== 32'(hist_ref[v])) bad_hist = bad_hist + 1;
        end
        check32({tag, "_histograma_exacto"}, 32'd0, 32'(bad_hist));

        bad_out = 0;
        for (int i = 0; i < NPIX; i++) begin
            host_read(OUT_BASE + 32'(i * 4), rd);
            if (rd !== ((32'(pixels[i]) >= th) ? 32'd255 : 32'd0)) bad_out = bad_out + 1;
        end
        check32({tag, "_binarizacion_exacta"}, 32'd0, 32'(bad_out));

        host_read(IMEM_BASE, rd);
        check32({tag, "_imem_protegida"}, first_instr, rd);
    endtask

    // ---------------- Secuencia de pruebas ----------------
    initial begin
        logic [31:0] rd;
        logic [31:0] out_prev;

        clk          = 1'b0;
        rst_n        = 1'b0;
        vjtag_addr   = '0;
        vjtag_wdata  = '0;
        vjtag_we     = 1'b0;
        vjtag_valid  = 1'b0;
        stall_inject <= 1'b0;
        tests_run    = 0;
        errors       = 0;

        repeat (5) @(posedge clk);
        rst_n = 1'b1;
        repeat (2) @(posedge clk);

        // Estado inicial
        host_read(STATUS, rd);
        check32("reset_status", 32'h0, rd);

        // Carga de la imagen por el host (R/W en IMG_IN)
        for (int i = 0; i < NPIX; i++) begin
            pixels[i] = 8'((i * 73 + (i >> 3) * 29 + 7) & 8'hFF);
            host_write(IN_BASE + 32'(i * 4), 32'(pixels[i]));
        end
        host_read(IN_BASE + 32'(5 * 4), rd);
        check32("img_in_lectura_host", 32'(pixels[5]), rd);
        host_write(IMG_SIZE, NPIX);

        // Permisos del host: IMG_OUT es RO para el host (la escritura no cambia el contenido)
        host_read(OUT_BASE, out_prev);
        host_write(OUT_BASE, 32'h0000_00AA);
        host_read(OUT_BASE, rd);
        check32("img_out_ro_para_host", out_prev, rd);
        host_read(32'h0005_0008, rd);
        check32("hueco_0x50008_raz", 32'h0, rd);

        host_read(IMEM_BASE, first_instr);

        // Ejecución 1: sin stalls, con colisiones del host
        run_and_check("run1", 32'd128);

        // Ejecución 2: segundo start (PC vuelve a 0), stalls en ambos buses del CPU
        fork
            begin : stall_gen
                forever begin
                    repeat (5) @(posedge clk);
                    stall_inject <= 1'b1;
                    repeat (2) @(posedge clk);
                    stall_inject <= 1'b0;
                end
            end
        join_none
        run_and_check("run2_stalls", 32'd64);
        disable stall_gen;
        stall_inject <= 1'b0;

        check32("sin_instruccion_ilegal", 32'h0, {31'b0, illegal_seen});

        $display("==================================================");
        $display("Tests: %0d, Errors: %0d", tests_run, errors);
        if (errors == 0) begin
            $display("ALL_TESTS_PASSED");
        end
        $display("==================================================");
        $finish;
    end

endmodule : tb_system_top
