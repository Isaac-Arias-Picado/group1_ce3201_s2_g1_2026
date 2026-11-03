import cpu_pkg::*;

module control_unit (
    input  logic        clk,
    input  logic        rst_n,

    // Señales de decodificación desde el IR (Instruction Register)
    input  logic [6:0]  opcode,
    input  logic [2:0]  funct3,
    input  logic        zero,       // Bandera Zero de la ALU

    // Señales de Ready/Valid de los buses Harvard
    input  logic        i_ready,    // Bus de Instrucciones listo
    input  logic        d_ready,    // Bus de Datos listo

    // Salidas hacia el Datapath
    output ctrl_signals_t ctrl,
    output state_t      current_state
);

    state_t next_state;


    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) current_state <= FETCH;
        else        current_state <= next_state;
    end

    always_comb begin
        next_state = current_state;

        case (current_state)
            FETCH: begin
                if (i_ready) next_state = DECODE;
            end

            DECODE: begin
                unique case (opcode)
                    7'b0000011: next_state = MEM_ADR;    // lw
                    7'b0100011: next_state = MEM_ADR;    // sw
                    7'b0110011: next_state = EXECUTE;    // R-Type
                    7'b0010011: next_state = EXECUTE;    // I-Type ALU
                    7'b1100011: next_state = BRANCH;     // Branch
                    7'b1101111: next_state = JUMP;       // JAL
                    7'b1100111: next_state = JUMP;       // JALR
                    7'b0110111: next_state = LUI;        // LUI
                    default:    next_state = FETCH;      // Instrucción inválida
                endcase
            end

            MEM_ADR: begin
                if (opcode == 7'b0000011) next_state = MEM_READ;  // lw
                else                      next_state = MEM_WRITE; // sw
            end

            MEM_READ: begin
                // STALL: Si el bus de datos no tiene el dato, nos congelamos
                if (d_ready) next_state = MEM_WB;
            end

            MEM_WRITE: begin
                // STALL: Esperamos que el bus de datos acepte la escritura
                if (d_ready) next_state = FETCH;
            end

            MEM_WB: begin
                next_state = FETCH;
            end

            EXECUTE: begin
                next_state = ALU_WB;
            end

            ALU_WB: begin
                next_state = FETCH;
            end

            BRANCH: begin
                next_state = FETCH;
            end

            JUMP: begin
                next_state = FETCH;
            end
            
            LUI: begin
                next_state = FETCH;
            end

            default: next_state = FETCH;
        endcase
    end

    always_comb begin
        // Valores por defecto (NOP)
        ctrl = '0;

        case (current_state)
            FETCH: begin
                ctrl.pc_write = 1'b0; // Si hay stall, el PC no avanza 
                ctrl.ir_write = i_ready; 
                ctrl.alu_src_a = 2'b00; // PC
                ctrl.alu_src_b = 2'b10; // 4
                ctrl.alu_op    = 4'b0000; // ADD (PC+4)
                ctrl.pc_src    = 2'b00;
                ctrl.mem_read  = 1'b0;
            end

            DECODE: begin
                // Solo lectura de registros (se hace por cableado en Datapath)
                ctrl.alu_src_a = 2'b00; // PC
                ctrl.alu_src_b = 2'b01; // Imm (para calcular branches)
                ctrl.alu_op    = 4'b0000; // ADD
            end

            MEM_ADR: begin
                ctrl.alu_src_a = 2'b01; // rs1
                ctrl.alu_src_b = 2'b01; // Imm
                ctrl.alu_op    = 4'b0000; // ADD (rs1 + offset)
            end

            MEM_READ: begin
                ctrl.mem_read = 1'b1;
                // Si el bus está listo, el dato llega al final del ciclo
            end

            MEM_WB: begin
                ctrl.reg_write = 1'b1;
                ctrl.wb_src    = 2'b01; // Dato de Memoria
            end

            MEM_WRITE: begin
                ctrl.mem_write = d_ready; // Solo escribimos cuando la RAM dice ready
            end

            EXECUTE: begin
                ctrl.alu_src_a = 2'b01; // rs1
                ctrl.alu_src_b = (opcode == 7'b0110011) ? 2'b00 : 2'b01; // rs2 (R) o Imm (I)
                
                // Decodificación de la operación de la ALU
                unique case (funct3)
                    3'b000: ctrl.alu_op = (opcode == 7'b0110011 && funct3[2]) ? 4'b0001 : 4'b0000; // SUB o ADD
                    3'b001: ctrl.alu_op = 4'b0101; // SLL
                    3'b010: ctrl.alu_op = 4'b1000; // SLT
                    3'b011: ctrl.alu_op = 4'b1001; // SLTU
                    3'b100: ctrl.alu_op = 4'b0100; // XOR
                    3'b101: ctrl.alu_op = 4'b0110; // SRL / SRA (simplificado)
                    3'b110: ctrl.alu_op = 4'b0011; // OR
                    3'b111: ctrl.alu_op = 4'b0010; // AND
                    default: ctrl.alu_op = 4'b0000; 
                endcase
            end

            ALU_WB: begin
                ctrl.reg_write = 1'b1;
                ctrl.wb_src    = 2'b00; // Resultado de la ALU
            end

            BRANCH: begin
                ctrl.pc_write = 1'b1;
                // Lógica simplificada: Si Zero=1 y es BEQ (funct3==000), saltamos
                if (zero && (funct3 == 3'b000)) ctrl.pc_src = 2'b01; 
                else                            ctrl.pc_src = 2'b00;
            end

            JUMP: begin
                ctrl.pc_write = 1'b1;
                ctrl.pc_src   = 2'b10;
                // JAL (1101111) escribe PC+4 en rd. JALR (1100111) también.
                ctrl.reg_write = 1'b1;
                ctrl.wb_src    = 2'b10; // PC+4
            end

            LUI: begin
                ctrl.reg_write = 1'b1;
                ctrl.wb_src    = 2'b11; // Inmediato LUI (se maneja en el mux del Datapath)
            end
        endcase
    end

endmodule : control_unit