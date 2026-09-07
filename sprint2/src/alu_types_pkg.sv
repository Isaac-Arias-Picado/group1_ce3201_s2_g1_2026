package alu_types_pkg;
  typedef enum logic [2:0] { //Enumeraciones
    ADD = 3'b000,
    SUB = 3'b001,
    AND = 3'b010,
    OR  = 3'b011,
    XOR = 3'b100,
    SLL = 3'b101,
    SRL = 3'b110,
    SRA = 3'b111 
  } alu_op_t;

  typedef struct packed { //Banderas de estado
    logic Zero;
    logic Negative;
    logic Carry;
    logic Overflow;
  } flags_t;

endpackage : alu_types_pkg