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

    // Señales de control generadas por la CU
    typedef struct packed {
        logic       pc_write;
        logic       ir_write;
        logic [1:0] pc_src;      // 00: PC+4, 01: Branch, 10: JAL/JALR
        logic       reg_write;
        logic [1:0] wb_src;      // 00: ALU, 01: Memoria, 10: PC+4
        logic [1:0] alu_src_a;   // 00: PC, 01: rs1
        logic [1:0] alu_src_b;   // 00: rs2, 01: Imm, 10: 4
        logic [3:0] alu_op;      // Operación para la ALU
        logic       mem_read;
        logic       mem_write;
    } ctrl_signals_t;

endpackage : cpu_pkg