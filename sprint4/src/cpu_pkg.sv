package cpu_pkg;

    // Estados de la FSM Multiciclo
    typedef enum logic [3:0] {
        FETCH,          // Trae la instrucción
        DECODE,         // Lee registros y decodifica
        MEM_ADR,        // Calcula dirección para lw/sw
        MEM_READ,       // Espera el dato de memoria (d_ready)
        MEM_WB,         // Escribe el dato leído en el regfile
        MEM_WRITE,      // Espera a que la memoria acepte la escritura (d_ready)
        EXECUTE,        // Ejecuta operación de la ALU (R-Type / I-Type)
        ALU_WB,         // Escribe el resultado de la ALU en el regfile
        BRANCH,         // Evalúa salto condicional
        JUMP,           // Salto incondicional (jal, jalr)
        LUI             // Carga inmediato superior
    } state_t;

    localparam logic [6:0] OPC_LOAD   = 7'b0000011;
    localparam logic [6:0] OPC_STORE  = 7'b0100011;
    localparam logic [6:0] OPC_OP     = 7'b0110011;
    localparam logic [6:0] OPC_OP_IMM = 7'b0010011;
    localparam logic [6:0] OPC_BRANCH = 7'b1100011;
    localparam logic [6:0] OPC_JAL    = 7'b1101111;
    localparam logic [6:0] OPC_JALR   = 7'b1100111;
    localparam logic [6:0] OPC_LUI    = 7'b0110111;

    localparam logic [2:0] F3_ADD_SUB = 3'b000;
    localparam logic [2:0] F3_SLL     = 3'b001;
    localparam logic [2:0] F3_SLT     = 3'b010;
    localparam logic [2:0] F3_SLTU    = 3'b011;
    localparam logic [2:0] F3_XOR     = 3'b100;
    localparam logic [2:0] F3_SRL_SRA = 3'b101;
    localparam logic [2:0] F3_OR      = 3'b110;
    localparam logic [2:0] F3_AND     = 3'b111;

    localparam logic [2:0] F3_BEQ     = 3'b000;
    localparam logic [2:0] F3_BNE     = 3'b001;
    localparam logic [2:0] F3_BLT     = 3'b100;
    localparam logic [2:0] F3_BGE     = 3'b101;

    localparam logic [31:0] PC_INCREMENT     = 32'd4;
    localparam logic [31:0] JALR_ALIGN_MASK  = 32'hFFFF_FFFE;
    localparam int          IMM_U_SHIFT      = 12;

    localparam logic [1:0] PC_SRC_PLUS4 = 2'b00;
    localparam logic [1:0] PC_SRC_JAL   = 2'b01;
    localparam logic [1:0] PC_SRC_JALR  = 2'b10;

    localparam logic [1:0] WB_SRC_ALU = 2'b00;
    localparam logic [1:0] WB_SRC_MEM = 2'b01;
    localparam logic [1:0] WB_SRC_PC4 = 2'b10;
    localparam logic [1:0] WB_SRC_IMM = 2'b11;

    // Codigo de operacion de la ALU: las 8 del Sprint 1 con op[3] = 0 y las
    // comparaciones del adaptador alu_rv32i con op[3] = 1
    localparam logic [3:0] ALU_OP_ADD  = {1'b0, alu_types_pkg::ADD};
    localparam logic [3:0] ALU_OP_SUB  = {1'b0, alu_types_pkg::SUB};
    localparam logic [3:0] ALU_OP_AND  = {1'b0, alu_types_pkg::AND};
    localparam logic [3:0] ALU_OP_OR   = {1'b0, alu_types_pkg::OR};
    localparam logic [3:0] ALU_OP_XOR  = {1'b0, alu_types_pkg::XOR};
    localparam logic [3:0] ALU_OP_SLL  = {1'b0, alu_types_pkg::SLL};
    localparam logic [3:0] ALU_OP_SRL  = {1'b0, alu_types_pkg::SRL};
    localparam logic [3:0] ALU_OP_SRA  = {1'b0, alu_types_pkg::SRA};
    localparam logic [3:0] ALU_OP_SLT  = 4'b1000;
    localparam logic [3:0] ALU_OP_SLTU = 4'b1001;

    localparam logic [1:0] ALU_A_PC  = 2'b00;
    localparam logic [1:0] ALU_A_RS1 = 2'b01;

    localparam logic [1:0] ALU_B_RS2  = 2'b00;
    localparam logic [1:0] ALU_B_IMM  = 2'b01;
    localparam logic [1:0] ALU_B_FOUR = 2'b10;

    // Señales de control generadas por la CU
    typedef struct packed {
        logic       pc_write;
        logic       ir_write;
        logic [1:0] pc_src;      // 00: PC+4, 01: JAL, 10: JALR
        logic       reg_write;
        logic [1:0] wb_src;      // 00: ALU, 01: Memoria, 10: PC+4, 11: Imm (LUI)
        logic [1:0] alu_src_a;   // 00: PC, 01: rs1
        logic [1:0] alu_src_b;   // 00: rs2, 01: Imm, 10: 4
        logic [3:0] alu_op;      // Operación para la ALU
        logic       mem_write;
    } ctrl_signals_t;

endpackage : cpu_pkg
