`timescale 1ns / 1ps

module tb_top_level;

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
        errors = 0;
        tests_run = 0;
        
        tck = 0; tdi = 0; udr = 0; ir_in = 0; v_cdr = 0; v_sdr = 0;
        
        // Llenar el resto de la RAM con 0 para evitar que procese 'x'
        for (int i = 4; i < 16384; i++) begin
            u_top.u_ram.mem[i] = 32'd0;
        end

        KEY = 4'b1111;
        #100 KEY[0] = 0; #100 KEY[0] = 1;
        #100;

        // 1. Configurar (TIMER_LIMIT más alto: 500,000 ciclos = 10 ms)
        jtag_write(32'h20004, 32'h00000000);
        jtag_write(32'h20008, 32'h00010000);
        jtag_write(32'h4000C, 32'd128);      
        jtag_write(32'h40008, 32'd500000);   

        // 2. Cargar 4 píxeles de prueba
        jtag_write(32'h00000, 32'd200); 
        jtag_write(32'h00004, 32'd50);  
        jtag_write(32'h00008, 32'd128); 
        jtag_write(32'h0000C, 32'd127); 

        // 3. Dar START
        jtag_write(32'h40000, 32'h00000001);

        ir_in = 2'b00;
        repeat (4) begin #10 tck = 1; #10 tck = 0; end
        // 4. Esperar a que termine (con timeout de 3 ms para darle tiempo)
        fork
            begin
                wait(u_top.fsm_done == 1);
                $display("-> ¡Procesamiento terminado exitosamente (done=1)!");
            end
            begin
                #3_000_000; // 3 ms virtual
                $display("-> ERROR: Timeout esperando done=1.");
                $display("   Estado actual de la FSM: %0d", u_top.u_custom.state);
                errors = errors + 1;
            end
        join_any
        disable fork;

        #100;

        // 5. Verificar resultados
        check32("Pixel 0 (200) -> 255", 32'd255, u_top.u_ram.mem[16384]);
        check32("Pixel 1 (50)  -> 0",   32'd0,   u_top.u_ram.mem[16385]);
        check32("Pixel 2 (128) -> 255", 32'd255, u_top.u_ram.mem[16386]);
        check32("Pixel 3 (127) -> 0",   32'd0,   u_top.u_ram.mem[16387]);

        $display("==================================================");
        $display("Tests: %0d, Errors: %0d", tests_run, errors);
        if (errors == 0) begin
            $display("ALL_TESTS_PASSED");
        end
        $display("==================================================");
        $finish;
    end

endmodule