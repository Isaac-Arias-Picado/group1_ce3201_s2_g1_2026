`timescale 1ns/1ps

// Testbench de vjtag_bus_bridge: escritura, handshake bajo stall, overrun, lectura.
// tck = 10 MHz, CLOCK_50 = 50 MHz (dominios asíncronos).
module tb_vjtag_bus_bridge;

    logic        tck               = 1'b0;
    logic        clk               = 1'b0;
    logic        aclr              = 1'b0;
    logic        rst_n             = 1'b0;

    logic [1:0]  ir_in             = 2'd0;
    logic        jtag_write_toggle = 1'b0;
    logic [31:0] jtag_addr         = '0;
    logic [31:0] jtag_data_out     = '0;
    logic [31:0] jtag_data_in;
    logic        jtag_overrun;

    logic [31:0] bus_addr;
    logic [31:0] bus_wdata;
    logic [31:0] bus_rdata;
    logic        bus_we;
    logic        bus_valid;
    logic        bus_ready;

    logic        stall             = 1'b0;   // 1 = el bus no acepta (emula ocupación)

    int errors    = 0;
    int tests_run = 0;

    vjtag_bus_bridge dut (
        .tck(tck), .aclr(aclr), .clk(clk), .rst_n(rst_n),
        .ir_in(ir_in), .jtag_write_toggle(jtag_write_toggle),
        .jtag_addr(jtag_addr), .jtag_data_out(jtag_data_out),
        .jtag_data_in(jtag_data_in), .jtag_overrun(jtag_overrun),
        .bus_addr(bus_addr), .bus_wdata(bus_wdata), .bus_we(bus_we),
        .bus_valid(bus_valid), .bus_ready(bus_ready), .bus_rdata(bus_rdata)
    );

    always #50 tck = ~tck;
    always #10 clk = ~clk;

    // Modelo de bus: RAM ideal de 1 ciclo, bloqueada por stall
    assign bus_ready = ~stall;

    logic [31:0] mem [0:255];
    assign bus_rdata = mem[bus_addr[9:2]];

    always @(posedge clk) begin
        if (bus_valid && bus_ready && bus_we)
            mem[bus_addr[9:2]] <= bus_wdata;
    end

    task automatic check1(input string name, input logic expected, input logic actual);
        tests_run++;
        if (actual !== expected) begin
            errors++;
            $display("FAIL: %s - esperado %b, obtenido %b", name, expected, actual);
        end else $display("PASS: %s", name);
    endtask

    task automatic check32(input string name, input logic [31:0] expected, input logic [31:0] actual);
        tests_run++;
        if (actual !== expected) begin
            errors++;
            $display("FAIL: %s - esperado %h, obtenido %h", name, expected, actual);
        end else $display("PASS: %s", name);
    endtask

    task automatic tck_wait(input int n);
        repeat (n) @(posedge tck);
    endtask

    // Escritura vJTAG: el dato y la dirección cambian en el mismo flanco que el toggle
    // (así lo hace vjtag_interface en UPDATE_DR con IR = WRITE)
    task automatic vjtag_write(input logic [31:0] a, input logic [31:0] d);
        @(posedge tck);
        jtag_addr         <= a;
        jtag_data_out     <= d;
        jtag_write_toggle <= ~jtag_write_toggle;
    endtask

    // Lectura vJTAG: SET_ADDR (IR=3) y luego READ (IR=2)
    task automatic vjtag_read(input logic [31:0] a);
        @(posedge tck);
        jtag_addr <= a;
        ir_in     <= 2'd3;
        tck_wait(2);
        ir_in     <= 2'd2;
        tck_wait(12);
        ir_in     <= 2'd0;
    endtask

    initial begin
        for (int i = 0; i < 256; i++) mem[i] = 32'h0;
        mem[12] = 32'hCAFE_0001;

        aclr = 1'b0; rst_n = 1'b0;
        repeat (5) @(posedge clk);
        aclr = 1'b1; rst_n = 1'b1;
        tck_wait(3);

        // ---- T1: escritura simple ----
        vjtag_write(32'h10, 32'hA5A5_0001);
        tck_wait(12);
        check32("escritura_simple", 32'hA5A5_0001, mem[4]);
        check1("sin_overrun_en_escritura_simple", 1'b0, jtag_overrun);

        // ---- T2: el dato queda fijo tras el disparo ----
        vjtag_write(32'h14, 32'h1111_1111);
        tck_wait(2);                                  // el puente ya capturó el comando
        jtag_addr     <= 32'h18;
        jtag_data_out <= 32'h2222_2222;
        tck_wait(12);
        check32("dato_fijo_tras_disparo", 32'h1111_1111, mem[5]);
        check32("no_hay_escritura_fantasma", 32'h0, mem[6]);

        // ---- T3: handshake bajo stall; dirección y dato estables ----
        stall = 1'b1;
        vjtag_write(32'h20, 32'hBEEF_0001);
        tck_wait(10);
        check1("valid_sostenido_bajo_stall", 1'b1, bus_valid);
        check32("addr_estable_bajo_stall", 32'h20, bus_addr);
        check32("wdata_estable_bajo_stall", 32'hBEEF_0001, bus_wdata);
        check32("sin_escritura_bajo_stall", 32'h0, mem[8]);
        stall = 1'b0;
        tck_wait(12);
        check32("escritura_tras_liberar_bus", 32'hBEEF_0001, mem[8]);
        check1("valid_baja_tras_aceptar", 1'b0, bus_valid);

        // ---- T4: un comando en vuelo y uno en cola: ninguno se pierde ----
        stall = 1'b1;
        vjtag_write(32'h24, 32'h0000_0001);   // en vuelo (bus detenido)
        tck_wait(10);
        vjtag_write(32'h28, 32'h0000_0002);   // va a la cola
        tck_wait(6);
        check1("sin_overrun_con_una_en_cola", 1'b0, jtag_overrun);

        // ---- T4b: tercer comando con la cola llena: overrun ----
        vjtag_write(32'h2C, 32'h0000_0003);
        tck_wait(6);
        check1("overrun_con_cola_llena", 1'b1, jtag_overrun);

        stall = 1'b0;
        tck_wait(30);
        check32("primero_en_vuelo_escrito", 32'h1, mem[9]);
        check32("segundo_en_cola_escrito", 32'h2, mem[10]);
        check32("tercero_rechazado_no_escrito", 32'h0, mem[11]);
        check1("overrun_sticky", 1'b1, jtag_overrun);

        // ---- T5: lectura por vJTAG ----
        vjtag_read(32'h30);
        check32("lectura_vjtag", 32'hCAFE_0001, jtag_data_in);

        // ---- T6: lectura tras escritura al mismo dirección ----
        vjtag_write(32'h30, 32'h0000_0BAD);
        tck_wait(12);
        vjtag_read(32'h30);
        check32("lectura_tras_escritura", 32'h0000_0BAD, jtag_data_in);

        // ---- T7: estado del puente por vJTAG (dirección reservada 0xFFFFFFF0) ----
        // bit0 busy, bit1 queue_full, bit2 overrun (sticky: quedó de T4b)
        stall = 1'b1;
        vjtag_write(32'h34, 32'h0000_0004);   // en vuelo
        tck_wait(10);
        vjtag_write(32'h38, 32'h0000_0005);   // en cola
        tck_wait(6);
        vjtag_read(32'hFFFF_FFF0);
        check32("estado_busy_cola_overrun", 32'h7, jtag_data_in);

        stall = 1'b0;
        tck_wait(30);
        vjtag_read(32'hFFFF_FFF0);
        check32("estado_libre_solo_overrun", 32'h4, jtag_data_in);
        check32("primero_T7_escrito", 32'h4, mem[13]);
        check32("segundo_T7_escrito", 32'h5, mem[14]);

        $display("==================================================");
        $display("Tests: %0d, Errors: %0d", tests_run, errors);
        if (errors == 0) $display("ALL_TESTS_PASSED");
        $display("==================================================");
        $finish;
    end

endmodule
