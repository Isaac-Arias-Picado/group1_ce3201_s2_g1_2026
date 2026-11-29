module datapath
    import cpu_pkg::*, alu_types_pkg::*;
(
    input  logic        clk,
    input  logic        rst_n,

    input  ctrl_signals_t ctrl,
    input  state_t      current_state,

    output logic [31:0] imem_addr,
    input  logic [31:0] imem_rdata,
    input  logic        imem_ready,

    output logic [31:0] dmem_addr,
    output logic [31:0] dmem_wdata,
    output logic        dmem_we,
    input  logic [31:0] dmem_rdata,
    input  logic        dmem_ready,

    output logic [6:0]  opcode,
    output logic [2:0]  funct3,
    output logic        funct7_bit5,
    output logic        illegal_opcode,
    output logic [31:0] pc_out
);

    logic [31:0] pc_reg, pc_next, pc_plus4;
    assign pc_plus4 = pc_reg + PC_INCREMENT;

    logic [31:0] ir_reg;
    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) ir_reg <= 32'd0;
        else if (ctrl.ir_write && imem_ready) ir_reg <= imem_rdata;
    end

    assign opcode      = ir_reg[6:0];
    assign funct3      = ir_reg[14:12];
    assign funct7_bit5 = ir_reg[30];
    assign imem_addr   = pc_reg;
    assign pc_out      = pc_reg;

    logic [31:0] imm_out;
    always_comb begin
        unique case (opcode)
            OPC_OP_IMM, OPC_LOAD, OPC_JALR:
                imm_out = {{20{ir_reg[31]}}, ir_reg[31:20]};
            OPC_STORE:
                imm_out = {{20{ir_reg[31]}}, ir_reg[31:25], ir_reg[11:7]};
            OPC_BRANCH:
                imm_out = {{19{ir_reg[31]}}, ir_reg[31], ir_reg[7],
                           ir_reg[30:25], ir_reg[11:8], 1'b0};
            OPC_LUI:
                imm_out = {ir_reg[31:IMM_U_SHIFT], {IMM_U_SHIFT{1'b0}}};
            OPC_JAL:
                imm_out = {{11{ir_reg[31]}}, ir_reg[31], ir_reg[19:12],
                           ir_reg[20], ir_reg[30:21], 1'b0};
            default: imm_out = 32'd0;
        endcase
    end

    logic [4:0]  rs1_idx, rs2_idx, rd_idx;
    logic [31:0] rs1_data, rs2_data, rd_wdata;

    assign rs1_idx = ir_reg[19:15];
    assign rs2_idx = ir_reg[24:20];
    assign rd_idx  = ir_reg[11:7];

    // Banco del Sprint 3: el puerto de la FSM recibe la escritura del CPU y el
    // puerto MMIO queda inactivo, porque el mapa no expone los registros.
    logic        unused_mmio_ready;
    logic [31:0] unused_mmio_rdata;
    logic        unused_mmio;

    regfile_32 u_regfile (
        .clk(clk), .rst_n(rst_n),
        .mmio_addr('0), .mmio_wdata('0), .mmio_we(1'b0), .mmio_valid(1'b0),
        .mmio_ready(unused_mmio_ready), .mmio_rdata(unused_mmio_rdata),
        .fsm_waddr(rd_idx), .fsm_wdata(rd_wdata), .fsm_we(ctrl.reg_write),
        .rs1_idx(rs1_idx), .rs2_idx(rs2_idx), .rs1_data(rs1_data), .rs2_data(rs2_data)
    );

    assign unused_mmio = &{1'b0, unused_mmio_ready, unused_mmio_rdata};

    logic [31:0] alu_src_a, alu_src_b, alu_result;
    flags_t      alu_flags;

    always_comb begin
        unique case (ctrl.alu_src_a)
            ALU_A_PC:   alu_src_a = pc_reg;
            ALU_A_RS1:  alu_src_a = rs1_data;
            default:    alu_src_a = rs1_data;
        endcase
        unique case (ctrl.alu_src_b)
            ALU_B_RS2:  alu_src_b = rs2_data;
            ALU_B_IMM:  alu_src_b = imm_out;
            ALU_B_FOUR: alu_src_b = PC_INCREMENT;
            default:    alu_src_b = rs2_data;
        endcase
    end

    alu #(.WIDTH(32)) u_alu (
        .src_a(alu_src_a), .src_b(alu_src_b), .op(alu_op_t'(ctrl.alu_op)),
        .result(alu_result), .flags(alu_flags)
    );

    // Los saltos solo usan Zero; N, C y V quedan disponibles en la ALU del Sprint 1.
    logic zero;
    logic unused_flags;
    assign zero         = alu_flags.Zero;
    assign unused_flags = &{1'b0, alu_flags.Negative, alu_flags.Carry, alu_flags.Overflow};

    // Decisión de branch (local al datapath para evitar loop con ctrl)
    logic branch_taken;
    always_comb begin
        unique case (funct3)
            F3_BEQ:  branch_taken = zero;    // BEQ
            F3_BNE:  branch_taken = ~zero;   // BNE
            F3_BLT:  branch_taken = ~zero;   // BLT (SLT da 0 si rs1>=rs2 -> zero=1 -> !zero=0)
            F3_BGE:  branch_taken = zero;    // BGE (SLT da 0 si rs1>=rs2 -> zero=1 -> taken)
            default: branch_taken = 1'b0;
        endcase
    end

    // Mux de PC: branch tiene prioridad local cuando estamos en BRANCH
    always_comb begin
        if (current_state == BRANCH) begin
            pc_next = branch_taken ? (pc_reg + imm_out) : pc_plus4;
        end else begin
            unique case (ctrl.pc_src)
                PC_SRC_PLUS4: pc_next = pc_plus4;
                PC_SRC_JAL:   pc_next = pc_reg + imm_out;
                PC_SRC_JALR:  pc_next = (rs1_data + imm_out) & JALR_ALIGN_MASK;
                default:      pc_next = pc_plus4;
            endcase
        end
    end

    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) pc_reg <= 32'd0;
        else if (ctrl.pc_write && (!ctrl.mem_write || dmem_ready)) pc_reg <= pc_next;
    end

    // Latch del read data: se muestrea en MEM_READ (dmem_ready=1),
    // no en MEM_WB, porque al pasar a MEM_WB el árbitro suelta el bus
    // y dmem_rdata queda con el valor de la transacción siguiente.
    logic [31:0] dmem_rdata_lat;
    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) dmem_rdata_lat <= 32'b0;
        else if ((current_state == MEM_READ) && dmem_ready)
            dmem_rdata_lat <= dmem_rdata;
    end

    always_comb begin
        unique case (ctrl.wb_src)
            WB_SRC_ALU: rd_wdata = alu_result;
            WB_SRC_MEM: rd_wdata = dmem_rdata_lat;
            WB_SRC_PC4: rd_wdata = pc_plus4;
            WB_SRC_IMM: rd_wdata = imm_out;
            default:    rd_wdata = alu_result;
        endcase
    end

    assign dmem_addr  = alu_result;
    assign dmem_wdata = rs2_data;
    assign dmem_we    = (current_state == MEM_WRITE);

    assign illegal_opcode = (opcode != OPC_LOAD)   && (opcode != OPC_STORE)  &&
                            (opcode != OPC_OP)     && (opcode != OPC_OP_IMM) &&
                            (opcode != OPC_BRANCH) && (opcode != OPC_JAL)    &&
                            (opcode != OPC_JALR)   && (opcode != OPC_LUI);

endmodule : datapath
