`timescale 1ns / 1ps

module tb_top_level_16k;

    localparam int TOTAL_PIXELS  = 16384;     // 128 x 128
    localparam int IN_BASE_WORD  = 0;         // x1 = 0x00000 / 4
    localparam int OUT_BASE_WORD = 16384;     // x2 = 0x10000 / 4
    localparam int TH            = 128;       // umbral (THRESHOLD)

    logic        CLOCK_50;
    logic [3:0]  KEY;
    logic [9:0]  SW;
    logic [9:0]  LEDR;
    logic [6:0]  HEX0, HEX1, HEX2, HEX3, HEX4, HEX5;

    logic        tck, tdi, tdo;
    logic [1:0]  ir_in;
    logic        v_cdr, v_sdr, udr;

    int errors;
    int tests_run;

    top_level u_top (
        .CLOCK_50(CLOCK_50), .KEY(KEY), .SW(SW),
        .LEDR(LEDR), .HEX0(HEX0), .HEX1(HEX1), .HEX2(HEX2),
        .HEX3(HEX3), .HEX4(HEX4), .HEX5(HEX5),
        .tck_ext(tck), .tdi_ext(tdi), .tdo_ext(tdo),
        .ir_in_ext(ir_in), .v_cdr_ext(v_cdr), .v_sdr_ext(v_sdr), .udr_ext(udr)
    );

    initial begin CLOCK_50 = 0; forever #10 CLOCK_50 = ~CLOCK_50; end

    // Patrón de entrada: recorre 0..255 con cruces alrededor del umbral
    function automatic logic [31:0] pix_in(input int i);
        return 32'((i * 37 + 11) % 256);
    endfunction

    task automatic jtag_write(input [31:0] addr, input [31:0] data);
        ir_in = 2'b11; #10;
        v_sdr = 1;
        for (int i = 0; i < 32; i++) begin tdi = addr[i]; #10; tck = 1; #10; tck = 0; end
        v_sdr = 0;
        udr = 1; #10; tck = 1; #10; tck = 0; #10; udr = 0;

        ir_in = 2'b01; #10;
        v_sdr = 1;
        for (int i = 0; i < 32; i++) begin tdi = data[i]; #10; tck = 1; #10; tck = 0; end
        v_sdr = 0;
        udr = 1; #10; tck = 1; #10; tck = 0; #10; udr = 0;
        #100;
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

    initial begin
        logic [31:0] exp_v;
        int          mism_out;
        int          mism_in;
        int          timeout_flag;

        errors    = 0;
        tests_run = 0;

        tck = 0; tdi = 0; udr = 0; ir_in = 0; v_cdr = 0; v_sdr = 0;
        KEY = 4'b1111;
        #100 KEY[0] = 0; #100 KEY[0] = 1;
        #100;

        // Precarga de la imagen directamente en la RAM (16384 escrituras vJTAG serían
        // muy lentas en simulación). Se hace después de la inicialización de la RAM.
        #10;
        for (int i = 0; i < TOTAL_PIXELS; i++)
            u_top.u_ram.mem[IN_BASE_WORD + i] = pix_in(i);
        // Región de salida con un patrón distinto: lo que no se escriba queda visible
        for (int i = 0; i < TOTAL_PIXELS; i++)
            u_top.u_ram.mem[OUT_BASE_WORD + i] = 32'hDEAD_BEEF;

        // Configuración por vJTAG
        jtag_write(32'h20004, 32'h0000_0000);   // x1 = input_base
        jtag_write(32'h20008, 32'h0001_0000);   // x2 = output_base (0x10000)
        jtag_write(32'h4000C, TH);              // THRESHOLD
        jtag_write(32'h40008, 32'd500000);      // TIMER_LIMIT (ciclos a 50 MHz)

        // START
        jtag_write(32'h40000, 32'h0000_0001);
        // Flush: el puente lanza el último comando en el siguiente flanco de tck
        ir_in = 2'b00;
        repeat (4) begin #10 tck = 1; #10 tck = 0; end

        // Esperar done, con límite de 20 ms de simulación
        timeout_flag = 0;
        fork
            begin
                wait (u_top.fsm_done == 1'b1);
                $display("-> done=1 en t=%0t", $time);
            end
            begin
                #20_000_000;
                timeout_flag = 1;
                $display("-> ERROR: timeout esperando done=1 (FSM en estado %0d)", int'(u_top.u_custom.state));
            end
        join_any
        disable fork;

        #100;

        // ---- Estado final de STATUS y FSM ----
        check32("done_sticky_en_STATUS_bit1", 32'd1, 32'(u_top.u_ctrl.done_sticky));
        check32("timeout_no_activo", 32'd0, 32'(u_top.u_ctrl.timeout_sticky));
        check32("busy_bajo_al_terminar", 32'd0, 32'(u_top.fsm_busy));
        check32("fsm_en_IDLE", 32'd0, 32'(int'(u_top.u_custom.state)));
        check32("sin_timeout_en_simulacion", 32'd0, 32'(timeout_flag));

        // ---- Binarización de los 16384 píxeles ----
        mism_out = 0;
        for (int i = 0; i < TOTAL_PIXELS; i++) begin
            exp_v = (pix_in(i) >= TH) ? 32'd255 : 32'd0;
            if (u_top.u_ram.mem[OUT_BASE_WORD + i] !== exp_v) begin
                mism_out++;
                if (mism_out <= 5)
                    $display("  salida px %0d: entrada=%0d esperado=%0d obtenido=%h",
                             i, pix_in(i), exp_v, u_top.u_ram.mem[OUT_BASE_WORD + i]);
            end
        end
        check32("16384_px_binarizados_sin_error", 32'd0, 32'(mism_out));

        // ---- La entrada no fue alterada ----
        mism_in = 0;
        for (int i = 0; i < TOTAL_PIXELS; i++) begin
            if (u_top.u_ram.mem[IN_BASE_WORD + i] !== pix_in(i))
                mism_in++;
        end
        check32("entrada_sin_alterar", 32'd0, 32'(mism_in));

        $display("==================================================");
        $display("Tests: %0d, Errors: %0d", tests_run, errors);
        if (errors == 0) $display("ALL_TESTS_PASSED");
        $display("==================================================");
        $finish;
    end

endmodule
