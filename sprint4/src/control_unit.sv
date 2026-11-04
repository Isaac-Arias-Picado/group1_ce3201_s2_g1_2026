import cpu_pkg::*;

module control_unit (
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
            FETCH:     if (i_ready) next_state = DECODE;
            DECODE: begin
                unique case (opcode)
                    7'b0000011: next_state = MEM_ADR;
                    7'b0100011: next_state = MEM_ADR;
                    7'b0110011: next_state = EXECUTE;
                    7'b0010011: next_state = EXECUTE;
                    7'b1100011: next_state = BRANCH;
                    7'b1101111: next_state = JUMP;
                    7'b1100111: next_state = JUMP;
                    7'b0110111: next_state = LUI;
                    default:    next_state = FETCH;
                endcase
            end
            MEM_ADR: begin
                if (opcode == 7'b0000011) next_state = MEM_READ;
                else                      next_state = MEM_WRITE;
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

    always_comb begin
        ctrl = '0;

        unique case (current_state)
            FETCH: begin
                ctrl.ir_write  = i_ready;
                ctrl.alu_src_a = 2'b00;
                ctrl.alu_src_b = 2'b10;
                ctrl.alu_op    = 4'b0000;
                ctrl.pc_src    = 2'b00;
            end

            DECODE: begin
                ctrl.alu_src_a = 2'b00;
                ctrl.alu_src_b = 2'b01;
                ctrl.alu_op    = 4'b0000;
            end

            MEM_ADR: begin
                ctrl.alu_src_a = 2'b01;
                ctrl.alu_src_b = 2'b01;
                ctrl.alu_op    = 4'b0000;
            end

            MEM_READ: begin
                ctrl.mem_read  = 1'b1;
                ctrl.alu_src_a = 2'b01;
                ctrl.alu_src_b = 2'b01;
                ctrl.alu_op    = 4'b0000;
            end

            MEM_WB: begin
                ctrl.reg_write = 1'b1;
                ctrl.wb_src    = 2'b01;
                ctrl.pc_write  = 1'b1;
            end

            MEM_WRITE: begin
                ctrl.mem_write = 1'b1;
                ctrl.pc_write  = d_ready;
                ctrl.alu_src_a = 2'b01;
                ctrl.alu_src_b = 2'b01;
                ctrl.alu_op    = 4'b0000;
            end

            EXECUTE: begin
                ctrl.alu_src_a = 2'b01;
                ctrl.alu_src_b = (opcode == 7'b0110011) ? 2'b00 : 2'b01;
                unique case (funct3)
                    3'b000: ctrl.alu_op = (opcode == 7'b0110011 && funct7_bit5) ? 4'b0001 : 4'b0000;
                    3'b001: ctrl.alu_op = 4'b0101;
                    3'b010: ctrl.alu_op = 4'b1000;
                    3'b011: ctrl.alu_op = 4'b1001;
                    3'b100: ctrl.alu_op = 4'b0100;
                    3'b101: ctrl.alu_op = funct7_bit5 ? 4'b0111 : 4'b0110;
                    3'b110: ctrl.alu_op = 4'b0011;
                    3'b111: ctrl.alu_op = 4'b0010;
                    default: ctrl.alu_op = 4'b0000;
                endcase
            end

            ALU_WB: begin
                ctrl.reg_write = 1'b1;
                ctrl.wb_src    = 2'b00;
                ctrl.pc_write  = 1'b1;
                ctrl.alu_src_a = 2'b01;
                ctrl.alu_src_b = (opcode == 7'b0110011) ? 2'b00 : 2'b01;
                unique case (funct3)
                    3'b000: ctrl.alu_op = (opcode == 7'b0110011 && funct7_bit5) ? 4'b0001 : 4'b0000;
                    3'b001: ctrl.alu_op = 4'b0101;
                    3'b010: ctrl.alu_op = 4'b1000;
                    3'b011: ctrl.alu_op = 4'b1001;
                    3'b100: ctrl.alu_op = 4'b0100;
                    3'b101: ctrl.alu_op = funct7_bit5 ? 4'b0111 : 4'b0110;
                    3'b110: ctrl.alu_op = 4'b0011;
                    3'b111: ctrl.alu_op = 4'b0010;
                    default: ctrl.alu_op = 4'b0000;
                endcase
            end

            BRANCH: begin
                // Solo configuramos ALU y pc_write. El datapath decide pc_src.
                ctrl.pc_write  = 1'b1;
                ctrl.alu_src_a = 2'b01;
                ctrl.alu_src_b = 2'b00;
                ctrl.pc_src    = 2'b00; // por defecto PC+4, el datapath lo ajusta
                unique case (funct3)
                    3'b000: ctrl.alu_op = 4'b0001; // BEQ: SUB
                    3'b001: ctrl.alu_op = 4'b0001; // BNE: SUB
                    3'b100: ctrl.alu_op = 4'b1000; // BLT: SLT
                    3'b101: ctrl.alu_op = 4'b1000; // BGE: SLT
                    default: ctrl.alu_op = 4'b0000;
                endcase
            end

            JUMP: begin
                ctrl.pc_write  = 1'b1;
                ctrl.reg_write = 1'b1;
                ctrl.wb_src    = 2'b10;
                ctrl.alu_src_a = 2'b01;
                ctrl.alu_src_b = 2'b01;
                ctrl.alu_op    = 4'b0000;
                ctrl.pc_src    = (opcode == 7'b1101111) ? 2'b01 : 2'b10;
            end

            LUI: begin
                ctrl.reg_write = 1'b1;
                ctrl.wb_src    = 2'b11;
                ctrl.pc_write  = 1'b1;
            end

            default: ctrl = '0;
        endcase
    end

endmodule : control_unit