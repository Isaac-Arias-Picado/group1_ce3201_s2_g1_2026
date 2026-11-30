module control_unit
    import cpu_pkg::*;
(
    input  logic        clk,
    input  logic        rst_n,

    input  logic [6:0]  opcode,
    input  logic [2:0]  funct3,
    input  logic        funct7_bit5,

    input  logic        i_ready,
    input  logic        d_ready,

    output ctrl_signals_t ctrl,
    output state_t        current_state
);

    state_t next_state;

    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) current_state <= FETCH;
        else        current_state <= next_state;
    end

    always_comb begin
        next_state = current_state;

        unique case (current_state)
            FETCH: begin
                if (i_ready) next_state = DECODE;
            end

            DECODE: begin
                unique case (opcode)
                    OPC_LOAD, OPC_STORE:  next_state = MEM_ADR;
                    OPC_OP, OPC_OP_IMM:   next_state = EXECUTE;
                    OPC_BRANCH:           next_state = BRANCH;
                    OPC_JAL, OPC_JALR:    next_state = JUMP;
                    OPC_LUI:              next_state = LUI;
                    default:              next_state = FETCH;
                endcase
            end

            MEM_ADR: begin
                if (opcode == OPC_LOAD) next_state = MEM_READ;
                else                    next_state = MEM_WRITE;
            end

            MEM_READ:  if (d_ready) next_state = MEM_WB;
            MEM_WRITE: if (d_ready) next_state = FETCH;

            MEM_WB:    next_state = FETCH;
            EXECUTE:   next_state = ALU_WB;
            ALU_WB:    next_state = FETCH;
            BRANCH:    next_state = FETCH;
            JUMP:      next_state = FETCH;
            LUI:       next_state = FETCH;
            default:   next_state = FETCH;
        endcase
    end

    // Las salidas de control solo dependen del estado y de la instrucción.
    // El datapath combina ir_write/pc_write con imem_ready/dmem_ready.
    always_comb begin
        ctrl = '0;

        unique case (current_state)
            FETCH: begin
                ctrl.ir_write  = 1'b1;
                ctrl.alu_src_a = ALU_A_PC;
                ctrl.alu_src_b = ALU_B_FOUR;
                ctrl.alu_op    = ALU_OP_ADD;
                ctrl.pc_src    = PC_SRC_PLUS4;
            end

            DECODE: begin
                ctrl.alu_src_a = ALU_A_PC;
                ctrl.alu_src_b = ALU_B_IMM;
                ctrl.alu_op    = ALU_OP_ADD;
            end

            MEM_ADR: begin
                ctrl.alu_src_a = ALU_A_RS1;
                ctrl.alu_src_b = ALU_B_IMM;
                ctrl.alu_op    = ALU_OP_ADD;
            end

            MEM_READ: begin
                ctrl.alu_src_a = ALU_A_RS1;
                ctrl.alu_src_b = ALU_B_IMM;
                ctrl.alu_op    = ALU_OP_ADD;
            end

            MEM_WB: begin
                ctrl.reg_write = 1'b1;
                ctrl.wb_src    = WB_SRC_MEM;
                ctrl.pc_write  = 1'b1;
            end

            MEM_WRITE: begin
                ctrl.mem_write = 1'b1;
                ctrl.pc_write  = 1'b1;
                ctrl.alu_src_a = ALU_A_RS1;
                ctrl.alu_src_b = ALU_B_IMM;
                ctrl.alu_op    = ALU_OP_ADD;
            end

            EXECUTE: begin
                ctrl.alu_src_a = ALU_A_RS1;
                ctrl.alu_src_b = (opcode == OPC_OP) ? ALU_B_RS2 : ALU_B_IMM;
                unique case (funct3)
                    F3_ADD_SUB: ctrl.alu_op = (opcode == OPC_OP && funct7_bit5) ? ALU_OP_SUB : ALU_OP_ADD;
                    F3_SLL:     ctrl.alu_op = ALU_OP_SLL;
                    F3_SLT:     ctrl.alu_op = ALU_OP_SLT;
                    F3_SLTU:    ctrl.alu_op = ALU_OP_SLTU;
                    F3_XOR:     ctrl.alu_op = ALU_OP_XOR;
                    F3_SRL_SRA: ctrl.alu_op = funct7_bit5 ? ALU_OP_SRA : ALU_OP_SRL;
                    F3_OR:      ctrl.alu_op = ALU_OP_OR;
                    F3_AND:     ctrl.alu_op = ALU_OP_AND;
                    default:    ctrl.alu_op = ALU_OP_ADD;
                endcase
            end

            ALU_WB: begin
                ctrl.reg_write = 1'b1;
                ctrl.wb_src    = WB_SRC_ALU;
                ctrl.pc_write  = 1'b1;
                ctrl.alu_src_a = ALU_A_RS1;
                ctrl.alu_src_b = (opcode == OPC_OP) ? ALU_B_RS2 : ALU_B_IMM;
                unique case (funct3)
                    F3_ADD_SUB: ctrl.alu_op = (opcode == OPC_OP && funct7_bit5) ? ALU_OP_SUB : ALU_OP_ADD;
                    F3_SLL:     ctrl.alu_op = ALU_OP_SLL;
                    F3_SLT:     ctrl.alu_op = ALU_OP_SLT;
                    F3_SLTU:    ctrl.alu_op = ALU_OP_SLTU;
                    F3_XOR:     ctrl.alu_op = ALU_OP_XOR;
                    F3_SRL_SRA: ctrl.alu_op = funct7_bit5 ? ALU_OP_SRA : ALU_OP_SRL;
                    F3_OR:      ctrl.alu_op = ALU_OP_OR;
                    F3_AND:     ctrl.alu_op = ALU_OP_AND;
                    default:    ctrl.alu_op = ALU_OP_ADD;
                endcase
            end

            BRANCH: begin
                // El datapath decide si se toma el salto a partir de zero y funct3
                ctrl.pc_write  = 1'b1;
                ctrl.alu_src_a = ALU_A_RS1;
                ctrl.alu_src_b = ALU_B_RS2;
                ctrl.pc_src    = PC_SRC_PLUS4;
                unique case (funct3)
                    F3_BEQ, F3_BNE: ctrl.alu_op = ALU_OP_SUB;
                    F3_BLT, F3_BGE: ctrl.alu_op = ALU_OP_SLT;
                    default:        ctrl.alu_op = ALU_OP_ADD;
                endcase
            end

            JUMP: begin
                ctrl.pc_write  = 1'b1;
                ctrl.reg_write = 1'b1;
                ctrl.wb_src    = WB_SRC_PC4;
                ctrl.alu_src_a = ALU_A_RS1;
                ctrl.alu_src_b = ALU_B_IMM;
                ctrl.alu_op    = ALU_OP_ADD;
                ctrl.pc_src    = (opcode == OPC_JAL) ? PC_SRC_JAL : PC_SRC_JALR;
            end

            LUI: begin
                ctrl.reg_write = 1'b1;
                ctrl.wb_src    = WB_SRC_IMM;
                ctrl.pc_write  = 1'b1;
            end

            default: ctrl = '0;
        endcase
    end

endmodule : control_unit
