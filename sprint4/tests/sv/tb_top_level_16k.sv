`timescale 1ns / 1ps

module tb_top_level_16k;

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
    int fd;

    // Variable global estática para el force
    integer i;

    localparam int IN_BASE_WORD  = 0;
    localparam int OUT_BASE_WORD = 16384;
    localparam int TOTAL_PIXELS  = 16384;

    top_level u_top (
        .CLOCK_50(CLOCK_50), .KEY(KEY), .SW(SW),
        .LEDR(LEDR), .HEX0(HEX0), .HEX1(HEX1), .HEX2(HEX2),
        .HEX3(HEX3), .HEX4(HEX4), .HEX5(HEX5),
        .tck_ext(tck), .tdi_ext(tdi), .tdo_ext(tdo),
        .ir_in_ext(ir_in), .v_cdr_ext(v_cdr), .v_sdr_ext(v_sdr), .udr_ext(udr)
    );

    initial begin CLOCK_50 = 0; forever #10 CLOCK_50 = ~CLOCK_50; end

    function automatic logic [31:0] pix_in(int idx);
        if (idx % 2 == 0) return 32'd200; // >= 128 -> 255
        else              return 32'd50;  // < 128  -> 0
    endfunction

    function automatic logic [31:0] expected_out(int idx);
        if (pix_in(idx) >= 128) return 32'd255;
        else                    return 32'd0;
    endfunction

    // Lee x5 directamente del regfile
    function automatic logic [31:0] read_x5();
        return u_top.u_regfile.reg_flat[5*32 +: 32];
    endfunction

    task automatic jtag_write(input [31:0] addr, input [31:0] data);
        ir_in = 2'b11; #10;
        v_sdr = 1;
        for (int j = 0; j < 32; j++) begin tdi = addr[j]; #10; tck = 1; #10; tck = 0; end
        v_sdr = 0;
        udr = 1; #10; tck = 1; #10; tck = 0; #10; udr = 0;

        ir_in = 2'b01; #10;
        v_sdr = 1;
        for (int j = 0; j < 32; j++) begin tdi = data[j]; #10; tck = 1; #10; tck = 0; end
        v_sdr = 0;
        udr = 1; #10; tck = 1; #10; tck = 0; #10; udr = 0;
        ir_in = 2'b00;
        repeat (4) begin
            #10;
            tck = 1;
            #10;
            tck = 0;
        end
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
        errors = 0;
        tests_run = 0;

        tck = 0; tdi = 0; udr = 0; ir_in = 0; v_cdr = 0; v_sdr = 0;

        KEY = 4'b1111;
        #100 KEY[0] = 0; #100 KEY[0] = 1; // Reset
        #100;

        fd = $fopen("pixels_in.hex", "w");
        for (int k = 0; k < TOTAL_PIXELS; k++) begin
            $fdisplay(fd, "%08h", pix_in(k));
        end
        $fclose(fd);
        $readmemh("pixels_in.hex", u_top.u_ram.mem, IN_BASE_WORD, IN_BASE_WORD + TOTAL_PIXELS - 1);

        // Configurar registros por JTAG
        jtag_write(32'h20004, 32'h00000000); // x1 = input_base
        jtag_write(32'h20008, 32'h00010000); // x2 = output_base
        jtag_write(32'h4000C, 32'd128);      // THRESHOLD = 128
        jtag_write(32'h40008, 32'd500000);   // TIMER_LIMIT

        // Dar START
        jtag_write(32'h40000, 32'h00000001);

        // Esperar a que termine
        fork
            begin
                wait(u_top.fsm_done == 1);
                $display("-> Procesamiento de 16k terminado (done=1).");
            end
            begin
                #5_000_000; // 5 ms virtuales
                $display("-> ERROR: Timeout del testbench.");
                errors = errors + 1;
            end
        join_any
        disable fork;

        #100;

        // --- TEST 2: Verificar binarización ---
        $display("Test 2: Verificando binarizacion...");
        begin : block_verify
            automatic int temp_errors = 0;
            for (i = 0; i < TOTAL_PIXELS; i++) begin
                if (u_top.u_ram.mem[OUT_BASE_WORD + i] !== expected_out(i)) begin
                    if (temp_errors < 5)
                        $display("   Error en pixel %0d: esperado %0d, obtenido %0d", i, expected_out(i), u_top.u_ram.mem[OUT_BASE_WORD + i]);
                    temp_errors++;
                end
            end
            if (temp_errors == 0) check32("Binarizacion_16384_pixeles", 0, 0);
            else                  check32("Binarizacion_16384_pixeles", 0, temp_errors);
        end

        // --- TEST 3: done_sticky activo ---
        check32("done_sticky_activo", 32'h1, {31'b0, u_top.u_ctrl.done_sticky});

        // --- TEST 4: timeout inactivo ---
        check32("timeout_inactivo", 32'h0, {31'b0, u_top.timeout_raw});

        // --- TEST 5: FSM en IDLE ---
        check32("FSM_en_IDLE", 32'h0, {28'b0, u_top.u_custom.state});

        // --- TEST 6: Entrada sin alterar ---
        $display("Test 6: Verificando que la RAM de entrada no fue alterada...");
        begin : block_verify_in
            automatic int temp_errors_in = 0;
            for (i = 0; i < TOTAL_PIXELS; i++) begin
                if (u_top.u_ram.mem[IN_BASE_WORD + i] !== pix_in(i)) begin
                    temp_errors_in++;
                end
            end
            if (temp_errors_in == 0) check32("Entrada_sin_alterar", 0, 0);
            else                     check32("Entrada_sin_alterar", 0, temp_errors_in);
        end

        // --- TEST 7: Contador x5 ---
        check32("Contador_x5", 32'd16384, read_x5());

        // --- TEST 8: Timeout a mitad de frame ---
        $display("Test 8: Timeout a mitad de frame...");
        begin : block_partial
            int n_done;
            int bad;
            int j;

            for (j = 0; j < TOTAL_PIXELS; j++)
                u_top.u_ram.mem[OUT_BASE_WORD + j] = 32'hDEADBEEF;

            jtag_write(32'h40008, 32'd2000);
            jtag_write(32'h40000, 32'h00000001);

            wait (u_top.timeout_raw == 1'b1 || u_top.fsm_done == 1'b1);
            #100;

            n_done = read_x5();
            $display("   x5 tras timeout = %0d", n_done);

            check32("Timeout_x5_parcial", 32'd0,
                    (n_done > 0 && n_done < TOTAL_PIXELS) ? 32'd0 : 32'd1);

            bad = 0;
            for (j = 0; j < TOTAL_PIXELS; j++) begin
                if (j < n_done) begin
                    if (u_top.u_ram.mem[OUT_BASE_WORD + j] !== expected_out(j)) bad++;
                end else begin
                    if (u_top.u_ram.mem[OUT_BASE_WORD + j] !== 32'hDEADBEEF) bad++;
                end
            end
            check32("Timeout_x5_coincide_con_escritos", 32'd0, bad);
        end

        $display("==================================================");
        $display("Tests: %0d, Errors: %0d", tests_run, errors);
        if (errors == 0) begin
            $display("ALL_TESTS_PASSED");
        end
        $display("==================================================");
        $finish;
    end

endmodule