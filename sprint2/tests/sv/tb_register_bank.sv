module tb_register_bank;
    
    logic        clk;
    logic        rst_n;
    logic        write_enable;
    logic [1:0]  rd;
    logic [1:0]  rs1;
    logic [1:0]  rs2;
    logic [15:0] write_data;
    logic [15:0] read_data1;
    logic [15:0] read_data2;
    
    int errors;
    int tests_run;
    
    register_bank u_register_bank (
        .clk          (clk),
        .rst_n        (rst_n),
        .write_enable (write_enable),
        .rd           (rd),
        .rs1          (rs1),
        .rs2          (rs2),
        .write_data   (write_data),
        .read_data1   (read_data1),
        .read_data2   (read_data2)
    );
    
    always #5 clk = ~clk;
    
    task automatic check(
        input string test_name,
        input logic [15:0] expected,
        input logic [15:0] actual
    );
        tests_run = tests_run + 1;
        if (actual !== expected) begin
            errors = errors + 1;
            $display("FAIL: %s - Esperado: %h, Actual: %h", test_name, expected, actual);
        end else begin
            $display("PASS: %s", test_name);
        end
    endtask
    
    initial begin
        clk = 0;
        rst_n = 0;
        write_enable = 0;
        rd = 2'b00;
        rs1 = 2'b00;
        rs2 = 2'b00;
        write_data = 16'h0000;
        errors = 0;
        tests_run = 0;
        
        // Test 1: Reset
        #10 rst_n = 1;
        #10 rst_n = 0;
        #10 rst_n = 1;
        #10;
        check("Reset - read_data1", 16'h0000, read_data1);
        check("Reset - read_data2", 16'h0000, read_data2);
        
        // Test 2: Escribir y leer x1
        write_enable = 1;
        rd = 2'b01;
        write_data = 16'hAAAA;
        #10;
        write_enable = 0;
        rs1 = 2'b01;
        #10;
        check("Escribir x1 = AAAA", 16'hAAAA, read_data1);
        
        // Test 3: Escribir y leer x2
        write_enable = 1;
        rd = 2'b10;
        write_data = 16'h5555;
        #10;
        write_enable = 0;
        rs1 = 2'b10;
        #10;
        check("Escribir x2 = 5555", 16'h5555, read_data1);
        
        // Test 4: Escribir y leer x3
        write_enable = 1;
        rd = 2'b11;
        write_data = 16'hFFFF;
        #10;
        write_enable = 0;
        rs1 = 2'b11;
        #10;
        check("Escribir x3 = FFFF", 16'hFFFF, read_data1);
        
        // Test 5: Protección x0
        write_enable = 1;
        rd = 2'b00;
        write_data = 16'h1234;
        #10;
        write_enable = 0;
        rs1 = 2'b00;
        #10;
        check("Proteccion x0 - debe ser 0", 16'h0000, read_data1);
        
        // Test 6: Leer múltiples registros
        rs1 = 2'b01;
        rs2 = 2'b10;
        #10;
        check("Lectura rs1 = x1", 16'hAAAA, read_data1);
        check("Lectura rs2 = x2", 16'h5555, read_data2);
        
        // Test 7: Mantener valor sin write_enable
        write_enable = 0;
        rd = 2'b01;
        write_data = 16'hFFFF;
        #10;
        rs1 = 2'b01;
        #10;
        check("Mantener valor x1", 16'hAAAA, read_data1);
        
        // Resumen
        $display("==================================================");
        $display("Tests: %0d, Errors: %0d", tests_run, errors);
        if (errors == 0) begin
            $display("ALL_TESTS_PASSED");
        end
        $display("==================================================");
        $finish;
    end
    
endmodule
