module rv32i_cpu
    import cpu_pkg::*;
(
    input  logic        clk,
    input  logic        reset,

    output logic        imem_valid,
    input  logic        imem_ready,
    output logic [31:0] imem_addr,
    input  logic [31:0] imem_rdata,

    output logic        dmem_valid,
    input  logic        dmem_ready,
    output logic [31:0] dmem_addr,
    output logic        dmem_we,
    output logic [31:0] dmem_wdata,
    input  logic [31:0] dmem_rdata,

    output logic        illegal_instruction,

    // Observacion del estado interno (displays HEX en paso a paso)
    output logic [31:0] dbg_pc,
    output logic [3:0]  dbg_state
);

    logic rst_n;
    assign rst_n = ~reset;

    ctrl_signals_t ctrl;
    state_t        current_state;

    logic [6:0]  opcode;
    logic [2:0]  funct3;
    logic        funct7_bit5;
    logic        illegal_opcode_comb;

    control_unit u_cu (
        .clk(clk), .rst_n(rst_n),
        .opcode(opcode), .funct3(funct3), .funct7_bit5(funct7_bit5),
        .i_ready(imem_ready), .d_ready(dmem_ready),
        .ctrl(ctrl), .current_state(current_state)
    );

    datapath u_datapath (
        .clk(clk), .rst_n(rst_n),
        .ctrl(ctrl), .current_state(current_state),
        .imem_addr(imem_addr), .imem_rdata(imem_rdata), .imem_ready(imem_ready),
        .dmem_addr(dmem_addr), .dmem_wdata(dmem_wdata), .dmem_we(dmem_we),
        .dmem_rdata(dmem_rdata), .dmem_ready(dmem_ready),
        .opcode(opcode), .funct3(funct3), .funct7_bit5(funct7_bit5),
        .illegal_opcode(illegal_opcode_comb),
        .pc_out(dbg_pc)
    );

    assign dbg_state = current_state;

    assign imem_valid = (current_state == FETCH);
    assign dmem_valid = (current_state == MEM_READ) || (current_state == MEM_WRITE);

    always_ff @(posedge clk or posedge reset) begin
        if (reset) illegal_instruction <= 1'b0;
        else       illegal_instruction <= (current_state == DECODE) && illegal_opcode_comb;
    end

endmodule : rv32i_cpu
