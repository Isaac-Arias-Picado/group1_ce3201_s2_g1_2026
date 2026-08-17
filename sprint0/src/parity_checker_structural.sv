module parity_checker_structural (
    input  logic [3:0] data,
    input  logic       p_even,
    input  logic       p_odd,
    output logic       error_even,
    output logic       error_odd,
    output logic       valid
);
    logic intermedio_even;
    logic intermedio_odd1;
    logic intermedio_odd2;
    logic intermedio_valid;

    xor u1 (intermedio_even, data[0],data[2]);
    xor u2 (error_even, intermedio_even, p_even);

    xor u3 (intermedio_odd1, data[1],data[3]);
    xor u4 (intermedio_odd2, intermedio_odd1, p_odd);
    not u5 (error_odd, intermedio_odd2);

    or u6 (intermedio_valid, error_even, error_odd);
    not u7 (valid,intermedio_valid);

    // TODO: Implemente el chequeo de paridad utilizando ÚNICAMENTE 
    // compuertas primitivas (and, or, not, xor).
    
    // TODO: Asegúrese de utilizar una única sentencia por línea.
    
endmodule