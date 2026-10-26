module regfile_32 #(
    parameter int DATA_W = 32
) (
    input  logic              clk,
    input  logic              rst_n,

    // Puerto MMIO (host)
    input  logic [6:0]        mmio_addr,
    input  logic [DATA_W-1:0] mmio_wdata,
    input  logic              mmio_we,
    input  logic              mmio_valid,
    output logic              mmio_ready,
    output logic [DATA_W-1:0] mmio_rdata,

    // Puerto de escritura desde la FSM
    input  logic [4:0]        fsm_waddr,
    input  logic [DATA_W-1:0] fsm_wdata,
    input  logic              fsm_we,

    // Lectura combinacional (para ALU y FSM)
    input  logic [4:0]        rs1_idx,
    input  logic [4:0]        rs2_idx,
    output logic [DATA_W-1:0] rs1_data,
    output logic [DATA_W-1:0] rs2_data
);

    logic [31:0]          reg_we;
    logic [4:0]           mmio_idx;
    logic [32*DATA_W-1:0] reg_flat;

    assign mmio_idx = mmio_addr[6:2];

    // Backpressure: mientras la FSM escribe el banco, una escritura MMIO
    // se detiene (ready = 0) y el manager la mantiene. Las lecturas siempre
    // completan en el mismo ciclo.
    assign mmio_ready = ~(mmio_we & fsm_we);

    // x0 siempre cero
    assign reg_flat[0 +: DATA_W] = '0;

    // Decodificador de escritura: MMIO o FSM
    always_comb begin
        reg_we = '0;
        // La escritura MMIO solo se aplica cuando la FSM no escribe en este ciclo;
        // así write_data nunca toma el dato equivocado.
        if (mmio_valid && mmio_we && !fsm_we) begin
            reg_we[mmio_idx] = 1'b1;
        end
        if (fsm_we) begin
            reg_we[fsm_waddr] = 1'b1;   // FSM tiene prioridad
        end
        reg_we[0] = 1'b0;
    end

    // Mux de dato de escritura
    logic [DATA_W-1:0] write_data;
    always_comb begin
        if (fsm_we) write_data = fsm_wdata;
        else        write_data = mmio_wdata;
    end

    // x1..x31 instanciados discretamente
    genvar i;
    generate
        for (i = 1; i < 32; i++) begin : g_reg
            register_nb #(
                .WIDTH(DATA_W)
            ) u_reg (
                .clk  (clk),
                .rst_n(rst_n),
                .we   (reg_we[i]),
                .d    (write_data),
                .q    (reg_flat[i*DATA_W +: DATA_W])
            );
        end
    endgenerate

    // Lectura combinacional
    always_comb begin
        mmio_rdata = reg_flat[mmio_idx*DATA_W +: DATA_W];
        rs1_data   = reg_flat[rs1_idx*DATA_W +: DATA_W];
        rs2_data   = reg_flat[rs2_idx*DATA_W +: DATA_W];
    end

endmodule : regfile_32