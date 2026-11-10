import cpu_pkg::*;
import alu_types_pkg::*;

module datapath (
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
    output logic        zero,
    output logic        illegal_opcode
);

    logic [31:0] pc_reg, pc_next, pc_plus4;
    assign pc_plus4 = pc_reg + 32'd4;

    logic [31:0] ir_reg;
    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) ir_reg <= 32'd0;
        else if (ctrl.ir_write && imem_ready) ir_reg <= imem_rdata;
    end

    assign opcode      = ir_reg[6:0];
    assign funct3      = ir_reg[14:12];
    assign funct7_bit5 = ir_reg[30];
    assign imem_addr   = pc_reg;

    logic [31:0] imm_out;
    always_comb begin
        unique case (opcode)
            7'b0010011, 7'b0000011, 7'b1100111:
                imm_out = {{20{ir_reg[31]}}, ir_reg[31:20]};
            7'b0100011:
                imm_out = {{20{ir_reg[31]}}, ir_reg[31:25], ir_reg[11:7]};
            7'b1100011:
                imm_out = {{19{ir_reg[31]}}, ir_reg[31], ir_reg[7],
                           ir_reg[30:25], ir_reg[11:8], 1'b0};
            7'b0110111:
                imm_out = {ir_reg[31:12], 12'b0};
            7'b1101111:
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

    regfile_32 u_regfile (
        .clk(clk), .rst_n(rst_n),
        .mmio_addr(7'b0), .mmio_wdata(32'b0), .mmio_we(1'b0), .mmio_valid(1'b0),
        .mmio_ready(), .mmio_rdata(),
        .fsm_waddr(rd_idx), .fsm_wdata(rd_wdata), .fsm_we(ctrl.reg_write),
        .rs1_idx(rs1_idx), .rs2_idx(rs2_idx), .rs1_data(rs1_data), .rs2_data(rs2_data)
    );

    logic [31:0] alu_src_a, alu_src_b, alu_result;
    flags_t      alu_flags;

    always_comb begin
        unique case (ctrl.alu_src_a)
            2'b00:   alu_src_a = pc_reg;
            2'b01:   alu_src_a = rs1_data;
            default: alu_src_a = rs1_data;
        endcase
        unique case (ctrl.alu_src_b)
            2'b00:   alu_src_b = rs2_data;
            2'b01:   alu_src_b = imm_out;
            2'b10:   alu_src_b = 32'd4;
            default: alu_src_b = rs2_data;
        endcase
    end

    alu #(.WIDTH(32)) u_alu (
        .src_a(alu_src_a), .src_b(alu_src_b), .op(alu_op_t'(ctrl.alu_op)),
        .result(alu_result), .flags(alu_flags)
    );

    assign zero = alu_flags.Zero;

    // Decisión de branch (local al datapath para evitar loop con ctrl)
    logic branch_taken;
    always_comb begin
        unique case (funct3)
            3'b000:  branch_taken = zero;    // BEQ
            3'b001:  branch_taken = ~zero;   // BNE
            3'b100:  branch_taken = ~zero;   // BLT (SLT da 0 si rs1>=rs2 -> zero=1 -> !zero=0)
            3'b101:  branch_taken = zero;    // BGE (SLT da 0 si rs1>=rs2 -> zero=1 -> taken)
            default: branch_taken = 1'b0;
        endcase
    end

    // Mux de PC: branch tiene prioridad local cuando estamos en BRANCH
    always_comb begin
        if (current_state == BRANCH) begin
            pc_next = branch_taken ? (pc_reg + imm_out) : pc_plus4;
        end else begin
            unique case (ctrl.pc_src)
                2'b00:   pc_next = pc_plus4;
                2'b01:   pc_next = pc_reg + imm_out;
                2'b10:   pc_next = (rs1_data + imm_out) & 32'hFFFF_FFFE;
                default: pc_next = pc_plus4;
            endcase
        end
    end

    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n)             pc_reg <= 32'd0;
        else if (ctrl.pc_write) pc_reg <= pc_next;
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
            2'b00:   rd_wdata = alu_result;
            2'b01:   rd_wdata = dmem_rdata_lat;
            2'b10:   rd_wdata = pc_plus4;
            2'b11:   rd_wdata = imm_out;
            default: rd_wdata = alu_result;
        endcase
    end

    assign dmem_addr  = alu_result;
    assign dmem_wdata = rs2_data;
    assign dmem_we    = (current_state == MEM_WRITE);

    assign illegal_opcode = (opcode != 7'b0000011) && (opcode != 7'b0100011) &&
                            (opcode != 7'b0110011) && (opcode != 7'b0010011) &&
                            (opcode != 7'b1100011) && (opcode != 7'b1101111) &&
                            (opcode != 7'b1100111) && (opcode != 7'b0110111);

endmodule