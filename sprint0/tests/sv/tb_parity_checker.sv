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
    int error_count;
    int test_count;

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

    initial begin
        $display("Starting testbench for parity_checker...");
                // Casos de prueba
        test_count = 0;
        error_count = 0;

        // Caso 1: Ambos correctos
        test_count++;
        data = 4'b0000; p_even = 0; p_odd = 1;
        #10;
        verificar(0, 0, 1, "Caso 1: Ambos correctos");

        // Caso 2: Error en grupo par
        test_count++;
        data = 4'b0001; p_even = 0; p_odd = 1;
        #10;
        verificar(1, 0, 0, "Caso 2: Error en grupo par");

        // Caso 3: Error en grupo impar
        test_count++;
        data = 4'b0000; p_even = 0; p_odd = 0;
        #10;
        verificar(0, 1, 0, "Caso 3: Error en grupo impar");

        // Caso 4: Ambos incorrectos
        test_count++;
        data = 4'b0001; p_even = 0; p_odd = 0;
        #10;
        verificar(1, 1, 0, "Caso 4: Ambos incorrectos");

        // Caso 5: Todos unos correcto
        test_count++;
        data = 4'b1111; p_even = 0; p_odd = 1;
        #10;
        verificar(0, 0, 1, "Caso 5: Todos unos correcto");

        // Resumen
        $display("Tests: %0d, Errors: %0d", test_count, error_count);
        if (error_count == 0) $display("ALL TESTS PASSED");
        else $display("SOME TESTS FAILED");
        #10us;
        $display("Testbench completed.");
        $finish;
    end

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

endmodule