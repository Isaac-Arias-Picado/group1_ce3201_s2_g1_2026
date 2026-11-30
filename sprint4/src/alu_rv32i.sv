// ALU del CPU: la ALU del Sprint 1 resuelve las 8 operaciones base y este
// adaptador agrega SLT y SLTU, identificadas por op[3].
module alu_rv32i
    import alu_types_pkg::*, cpu_pkg::*;
#(
    parameter int WIDTH = 32
) (
    input  logic [WIDTH-1:0] src_a,
    input  logic [WIDTH-1:0] src_b,
    input  logic [3:0]       op,
    output logic [WIDTH-1:0] result,
    output flags_t           flags
);

    logic [WIDTH-1:0] base_result;
    flags_t           base_flags;
    logic             less;
    alu_op_t          base_op;

    assign base_op = alu_op_t'(op[2:0]);

    alu #(
        .WIDTH(WIDTH)
    ) u_alu (
        .src_a (src_a),
        .src_b (src_b),
        .op    (base_op),
        .result(base_result),
        .flags (base_flags)
    );

    always_comb begin
        unique case (op)
            ALU_OP_SLT:  less = ($signed(src_a) < $signed(src_b));
            ALU_OP_SLTU: less = (src_a < src_b);
            default:     less = 1'b0;
        endcase
    end

    // Con op[3] el resultado es 0 o 1: Negative, Carry y Overflow quedan en 0
    always_comb begin
        result = base_result;
        flags  = base_flags;
        if (op[3]) begin
            result     = WIDTH'(less);
            flags      = '0;
            flags.Zero = ~less;
        end
    end

endmodule : alu_rv32i
