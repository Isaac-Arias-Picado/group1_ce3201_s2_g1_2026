module tb_parity_checker();
    
    logic [3:0] data;
    logic p_even;
    logic p_odd;
    logic error_even_behavioral;
    logic error_odd_behavioral;
    logic valid_behavioral;
    logic error_even_structural;
    logic error_odd_structural;
    logic valid_structural;

    parity_checker_behavioral u_parity_checker_behavioral (
        .data(data),
        .p_even(p_even),
        .p_odd(p_odd),
        .error_even(error_even_behavioral),
        .error_odd(error_odd_behavioral),
        .valid(valid_behavioral)
    );

    parity_checker_structural u_parity_checker_structural (
        .data(data),
        .p_even(p_even),
        .p_odd(p_odd),
        .error_even(error_even_structural),
        .error_odd(error_odd_structural),
        .valid(valid_structural)
    );

    int error_count;
    int test_count;

    task verificar(
        input logic expected_error_even,
        input logic expected_error_odd,
        input logic expected_valid,
        input string test_name
    );
        if (error_even_behavioral !== expected_error_even ||
            error_odd_behavioral !== expected_error_odd ||
            valid_behavioral !== expected_valid) begin
            $display("FAIL BEHAVIORAL: %s", test_name);
            error_count++;
        end
        
        if (error_even_structural !== expected_error_even ||
            error_odd_structural !== expected_error_odd ||
            valid_structural !== expected_valid) begin
            $display("FAIL STRUCTURAL: %s", test_name);
            error_count++;
        end
        
        if (error_even_behavioral !== error_even_structural ||
            error_odd_behavioral !== error_odd_structural ||
            valid_behavioral !== valid_structural) begin
            $display("MISMATCH: %s", test_name);
            error_count++;
        end else begin
            $display("PASS: %s", test_name);
        end
    endtask

    initial begin
        error_count = 0;
        test_count = 0;

        $display("Starting testbench for parity_checker...");
        
        // Casos normales (0/1)
        test_count++;
        data = 4'b0000; p_even = 0; p_odd = 1;
        #10;
        verificar(0, 0, 1, "Caso 1: Ambos correctos (0000)");
        
        test_count++;
        data = 4'b0001; p_even = 0; p_odd = 1;
        #10;
        verificar(1, 0, 0, "Caso 2: Error en grupo par");
        
        test_count++;
        data = 4'b0000; p_even = 0; p_odd = 0;
        #10;
        verificar(0, 1, 0, "Caso 3: Error en grupo impar");
        
        test_count++;
        data = 4'b0001; p_even = 0; p_odd = 0;
        #10;
        verificar(1, 1, 0, "Caso 4: Ambos incorrectos");
        
        test_count++;
        data = 4'b1111; p_even = 0; p_odd = 1;
        #10;
        verificar(0, 0, 1, "Caso 5: Todos unos correcto");
        
        test_count++;
        data = 4'b1111; p_even = 1; p_odd = 0;
        #10;
        verificar(1, 1, 0, "Caso 6: Todos unos incorrecto");
        
        test_count++;
        data = 4'b1010; p_even = 1; p_odd = 0;
        #10;
        verificar(0, 0, 1, "Caso 7: 1010 correcto");
        
        test_count++;
        data = 4'b0101; p_even = 1; p_odd = 0;
        #10;
        verificar(0, 0, 1, "Caso 8: 0101 correcto");
        
        test_count++;
        data = 4'b1100; p_even = 0; p_odd = 1;
        #10;
        verificar(0, 0, 1, "Caso 9: 1100 correcto");
        
        test_count++;
        data = 4'b1001; p_even = 1; p_odd = 0;
        #10;
        verificar(0, 0, 1, "Caso 10: 1001 correcto");

        // Pruebas con Z
        test_count++;
        data = 4'b000Z; p_even = 0; p_odd = 1;
        #10;
        $display("Z Test 1: data[0]=Z -> BE=%b,%b,%b SE=%b,%b,%b", 
                 error_even_behavioral, error_odd_behavioral, valid_behavioral,
                 error_even_structural, error_odd_structural, valid_structural);
        
        test_count++;
        data = 4'b0000; p_even = 1'bz; p_odd = 1;
        #10;
        $display("Z Test 2: p_even=Z -> BE=%b,%b,%b SE=%b,%b,%b", 
                 error_even_behavioral, error_odd_behavioral, valid_behavioral,
                 error_even_structural, error_odd_structural, valid_structural);
        
        test_count++;
        data = 4'bZ000; p_even = 0; p_odd = 1;
        #10;
        $display("Z Test 3: data[3]=Z -> BE=%b,%b,%b SE=%b,%b,%b", 
                 error_even_behavioral, error_odd_behavioral, valid_behavioral,
                 error_even_structural, error_odd_structural, valid_structural);

        // Pruebas con X
        test_count++;
        data = 4'b00X0; p_even = 0; p_odd = 1;
        #10;
        $display("X Test 1: data[1]=X -> BE=%b,%b,%b SE=%b,%b,%b", 
                 error_even_behavioral, error_odd_behavioral, valid_behavioral,
                 error_even_structural, error_odd_structural, valid_structural);
        
        test_count++;
        data = 4'b0000; p_even = 0; p_odd = 1'bx;
        #10;
        $display("X Test 2: p_odd=X -> BE=%b,%b,%b SE=%b,%b,%b", 
                 error_even_behavioral, error_odd_behavioral, valid_behavioral,
                 error_even_structural, error_odd_structural, valid_structural);
        
        test_count++;
        data = 4'b0X00; p_even = 0; p_odd = 1;
        #10;
        $display("X Test 3: data[2]=X -> BE=%b,%b,%b SE=%b,%b,%b", 
                 error_even_behavioral, error_odd_behavioral, valid_behavioral,
                 error_even_structural, error_odd_structural, valid_structural);

        // Resumen
        $display("Tests: %0d, Errors: %0d", test_count, error_count);
        if (error_count == 0) $display("ALL TESTS PASSED");
        else $display("SOME TESTS FAILED");
        
        #10;
        $display("Testbench completed.");
        $finish;
    end

endmodule