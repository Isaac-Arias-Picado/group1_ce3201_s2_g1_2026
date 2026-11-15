module alu import alu_types_pkg::*; #(
  parameter WIDTH = 32
) (
  input  logic [WIDTH-1:0] src_a,
  input  logic [WIDTH-1:0] src_b,
  input  alu_op_t          op,
  output logic [WIDTH-1:0] result,
  output flags_t           flags
);

  logic [WIDTH-1:0]  operand_b;
  logic [WIDTH:0]    sum_result;

  // Detecta overflow para suma/resta
  function automatic logic detect_overflow(
    logic msb_a,
    logic msb_b,
    logic msb_result
  );
    return ((~msb_a & ~msb_b & msb_result) | (msb_a & msb_b & ~msb_result));
  endfunction

  always_comb begin
    // Para SUB, se usa el complemento a 2
    unique case (op)
      SUB: operand_b = (~src_b + 1'b1);
      default: operand_b = src_b;
    endcase
    
    sum_result = src_a + operand_b;

    unique case (op)
      ADD, SUB: result = sum_result[WIDTH-1:0];
      AND:      result = src_a & src_b;
      OR:       result = src_a | src_b;
      XOR:      result = src_a ^ src_b;
      SLL:      result = src_a << src_b[$clog2(WIDTH)-1:0];
      SRL:      result = src_a >> src_b[$clog2(WIDTH)-1:0];
      SRA:      result = $signed(src_a) >>> src_b[$clog2(WIDTH)-1:0];
      
      // Nuevas operaciones RV32I
      SLT:      result = ($signed(src_a) < $signed(src_b)) ? WIDTH'(1) : '0;
      SLTU:     result = (src_a < src_b) ? WIDTH'(1) : '0;
      
      default:  result = {WIDTH{1'b0}};
    endcase

    // Banderas de estado (Zero y Negative se actualizan para todas las operaciones)
    flags.Zero     = (result == {WIDTH{1'b0}});
    flags.Negative = result[WIDTH-1];

    // Carry y Overflow solo aplican para suma y resta
    if (op == ADD || op == SUB) begin
      flags.Carry    = sum_result[WIDTH];
      flags.Overflow = detect_overflow(src_a[WIDTH-1], operand_b[WIDTH-1], result[WIDTH-1]);
    end else begin
      flags.Carry    = 1'b0;
      flags.Overflow = 1'b0;
    end
  end

endmodule : alu
