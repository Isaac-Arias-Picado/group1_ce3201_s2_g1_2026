module tb_x_propagation;
 
    import alu_types_pkg::*;
 
    logic [3:0] sw_ctrl;
    logic [2:0] src0_raw;
    logic [2:0] src1_raw;
    alu_op_t    op;
    logic       modo;
    logic [2:0] src_a_modo_a;
    logic [2:0] src_b_modo_a;
    logic [7:0] operand_8bit;
 
    logic [2:0] result_a;
    flags_t     flags_a;
 
    int errors;
    int tests_run;
    int informational_cases;
 
    ctrl_decoder u_ctrl_decoder (
        .sw_ctrl      (sw_ctrl),
        .src0_raw     (src0_raw),
        .src1_raw     (src1_raw),
        .op           (op),
        .modo         (modo),
        .src_a_modo_a (src_a_modo_a),
        .src_b_modo_a (src_b_modo_a),
        .operand_8bit (operand_8bit)
    );
 
    alu #(
        .WIDTH(3)
    ) u_alu_a (
        .src_a  (src_a_modo_a),
        .src_b  (src_b_modo_a),
        .op     (op),
        .result (result_a),
        .flags  (flags_a)
    );
 
    task automatic check_control_bus_case(
        input string      label,
        input logic [3:0] sw_ctrl_value,
        input logic [2:0] src0_value,
        input logic [2:0] src1_value
    );
        tests_run = tests_run + 1;
        sw_ctrl  = sw_ctrl_value;
        src0_raw = src0_value;
        src1_raw = src1_value;
        #1;
 
        if ($isunknown(op)) begin
            $display("X Test [%0s]: op es X con sw_ctrl=%b (esperado, sin default en el casting)", label, sw_ctrl_value);
        end
 
        if ($isunknown(result_a)) begin
            errors = errors + 1;
            $display("FAIL: [%0s] result_a quedo en X, el default de la ALU no contuvo la propagacion (sw_ctrl=%b)", label, sw_ctrl_value);
        end else begin
            $display("PASS: [%0s] result_a=%0d, sin propagacion de X desde el bus de control (sw_ctrl=%b)", label, result_a, sw_ctrl_value);
        end
 
        if ($isunknown(flags_a)) begin
            errors = errors + 1;
            $display("FAIL: [%0s] flags_a quedo en X (sw_ctrl=%b)", label, sw_ctrl_value);
        end
    endtask
 
    task automatic check_data_operand_case(
        input string      label,
        input logic [3:0] sw_ctrl_value,
        input logic [2:0] src0_value,
        input logic [2:0] src1_value
    );
        informational_cases = informational_cases + 1;
        sw_ctrl  = sw_ctrl_value;
        src0_raw = src0_value;
        src1_raw = src1_value;
        #1;
 
        $display("INFO: [%0s] corrupcion de datos. result_a=%0d, operand_8bit=%0d", label, result_a, operand_8bit);
    endtask
 
    initial begin
        errors = 0;
        tests_run = 0;
        informational_cases = 0;
 
        $display("Categoria 1: Bus de Control");
        check_control_bus_case("todo_x_control",     4'bxxxx, 3'b000, 3'b000);
        check_control_bus_case("opcode_x_parcial",   4'b0xx0, 3'b101, 3'b010);
        check_control_bus_case("modo_x",             4'bx000, 3'b011, 3'b001);
        check_control_bus_case("control_con_z",      4'bzz01, 3'b010, 3'b100);
        check_control_bus_case("caso_normal_control", 4'b0000, 3'b001, 3'b010);
 
        $display("Categoria 2: Datos Crudos");
        check_data_operand_case("operandos_x", 4'b0001, 3'bxxx, 3'b101);
        check_data_operand_case("operandos_z", 4'b0001, 3'b010, 3'bzzz);
 
        $display("==================================================");
        $display("Tests: %0d, Errors: %0d", tests_run, errors);
        $display("Casos informativos: %0d", informational_cases);
        if (errors == 0) begin
            $display("ALL_TESTS_PASSED");
        end
        $display("==================================================");
 
        $finish;
    end
 
endmodule
