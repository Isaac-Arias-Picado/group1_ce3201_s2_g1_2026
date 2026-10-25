module custom_logic
    import alu_types_pkg::*;
#(
    parameter int ADDR_W       = 32,
    parameter int DATA_W       = 32,
    parameter int TOTAL_PIXELS = 16384
) (
    input  logic              clk,
    input  logic              rst_n,

    // ============ Control desde control_regs ============
    input  logic              start,
    input  logic              soft_reset,
    input  logic [DATA_W-1:0] threshold,
    input  logic              timeout,

    // ============ Estado hacia control_regs ============
    output logic              busy,
    output logic              done,

    // ============ Bus (manager) ============
    output logic [ADDR_W-1:0] addr,
    output logic [DATA_W-1:0] wdata,
    output logic              we,
    output logic              valid,
    input  logic              ready,
    input  logic [DATA_W-1:0] rdata,

    // ============ Regfile: lectura ============
    output logic [4:0]        rs1_idx,
    output logic [4:0]        rs2_idx,
    input  logic [DATA_W-1:0] rs1_data,
    input  logic [DATA_W-1:0] rs2_data,

    // ============ Regfile: escritura ============
    output logic [4:0]        reg_waddr,
    output logic [DATA_W-1:0] reg_wdata,
    output logic              reg_we,

    // ============ ALU ============
    output logic [DATA_W-1:0] alu_src_a,
    output logic [DATA_W-1:0] alu_src_b,
    output alu_op_t           alu_op,
    input  logic [DATA_W-1:0] alu_result,
    input  var flags_t        alu_flags
);

    // ============ Convención de registros RISC-V ============
    localparam logic [4:0] REG_INPUT_BASE  = 5'd1;
    localparam logic [4:0] REG_OUTPUT_BASE = 5'd2;
    localparam logic [4:0] REG_PIXEL       = 5'd3;
    localparam logic [4:0] REG_THRESHOLD   = 5'd4;
    localparam logic [4:0] REG_PIXEL_COUNT = 5'd5;

    // ============ Estados ============
    typedef enum logic [3:0] {
        S_IDLE,
        S_LATCH,        // captura x1, x2 y escribe threshold en x4
        S_READ_REQ,     // pide píxel a RAM
        S_READ_WAIT,    // espera ready, captura pixel
        S_WRITE_PIX,    // escribe pixel en x3
        S_ALU,          // ALU calcula x3 - x4, captura bandera N
        S_WRITE_REQ,    // escribe resultado a RAM; avanza solo con ready
        S_FINISH,
        S_ABORT
    } state_t;

    state_t state, next_state;

    // ============ Registros internos ============
    logic [ADDR_W-1:0] input_base;
    logic [ADDR_W-1:0] output_base;
    logic [14:0]       pixel_idx;        // 15 bits: necesita representar 16384
    logic [DATA_W-1:0] pixel_reg;
    logic              done_reg;
    logic              alu_negative_reg; // captura la bandera N de la ALU
    logic              x5_pending;       // escritura de x5 un ciclo después de write_done

    localparam logic [14:0] LAST_IDX = 15'(TOTAL_PIXELS - 1);

    // Un píxel cuenta como completado solo cuando hay ready y no hay timeout.
    // Solo se usa en la lógica secuencial; no entra en reg_we para evitar un lazo
    // combinacional con fsm_ready.
    logic write_done;
    assign write_done = (state == S_WRITE_REQ) && ready && !timeout;

    // ============ Binarización ============
    // Si pixel < threshold → N=1 → 0. Si pixel >= threshold → N=0 → 255.
    logic [DATA_W-1:0] pixel_out;
    assign pixel_out = alu_negative_reg ? 32'd0 : 32'd255;

    // ============ Salidas del bus ============
    always_comb begin
        addr  = '0;
        wdata = '0;
        we    = 1'b0;
        valid = 1'b0;

        unique case (state)
            S_READ_REQ, S_READ_WAIT: begin
                addr  = input_base + (ADDR_W'(pixel_idx) << 2);
                we    = 1'b0;
                valid = 1'b1;
            end
            S_WRITE_REQ: begin
                addr  = output_base + (ADDR_W'(pixel_idx) << 2);
                wdata = pixel_out;
                we    = 1'b1;
                valid = 1'b1;
            end
            default: ;
        endcase
    end

    // ============ Escritura al regfile ============
    always_comb begin
        reg_we    = 1'b0;
        reg_waddr = 5'd0;
        reg_wdata = '0;

        unique case (state)
            S_IDLE: begin
                // Limpia x5 al arrancar, así un timeout nunca muestra el conteo de una corrida anterior
                if (start && !soft_reset) begin
                    reg_we    = 1'b1;
                    reg_waddr = REG_PIXEL_COUNT;
                    reg_wdata = '0;
                end
            end
            S_LATCH: begin
                reg_we    = 1'b1;
                reg_waddr = REG_THRESHOLD;
                reg_wdata = threshold;
            end
            S_WRITE_PIX: begin
                reg_we    = 1'b1;
                reg_waddr = REG_PIXEL;
                reg_wdata = pixel_reg;
            end
            default: ;
        endcase

        // x5 = píxeles completados. Se escribe un ciclo después de cada ready,
        // desde un registro, para no crear un lazo combinacional con fsm_ready.
        // Los estados siguientes a WRITE_REQ (READ_REQ, FINISH, ABORT) no escriben al regfile.
        if (x5_pending) begin
            reg_we    = 1'b1;
            reg_waddr = REG_PIXEL_COUNT;
            reg_wdata = {17'b0, pixel_idx};
        end
    end

    // ============ Selección de índices de lectura ============
    always_comb begin
        rs1_idx = REG_INPUT_BASE;
        rs2_idx = REG_OUTPUT_BASE;

        unique case (state)
            S_ALU: begin
                rs1_idx = REG_PIXEL;
                rs2_idx = REG_THRESHOLD;
            end
            default: ;
        endcase
    end

    // ============ Entradas a la ALU ============
    assign alu_src_a = rs1_data;
    assign alu_src_b = rs2_data;
    assign alu_op    = SUB;

    // ============ Próximo estado ============
    always_comb begin
        next_state = state;

        unique case (state)
            S_IDLE: begin
                if (start && !soft_reset) next_state = S_LATCH;
            end
            S_LATCH: begin
                if (timeout) next_state = S_ABORT;
                else         next_state = S_READ_REQ;
            end
            S_READ_REQ: begin
                if (timeout) next_state = S_ABORT;
                else         next_state = S_READ_WAIT;
            end
            S_READ_WAIT: begin
                if (timeout)      next_state = S_ABORT;
                else if (ready)   next_state = S_WRITE_PIX;
            end
            S_WRITE_PIX: begin
                if (timeout) next_state = S_ABORT;
                else         next_state = S_ALU;
            end
            S_ALU: begin
                if (timeout) next_state = S_ABORT;
                else         next_state = S_WRITE_REQ;
            end
            S_WRITE_REQ: begin
                if (timeout)     next_state = S_ABORT;
                else if (ready) begin
                    if (pixel_idx == LAST_IDX)
                        next_state = S_FINISH;
                    else
                        next_state = S_READ_REQ;
                end
            end
            S_FINISH: next_state = S_IDLE;
            S_ABORT:  next_state = S_IDLE;
            default:  next_state = S_IDLE;
        endcase
    end

    // ============ Lógica secuencial ============
    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            state            <= S_IDLE;
            input_base       <= '0;
            output_base      <= '0;
            pixel_idx        <= '0;
            pixel_reg        <= '0;
            done_reg         <= 1'b0;
            alu_negative_reg <= 1'b0;
            x5_pending       <= 1'b0;
        end
        else if (soft_reset) begin
            state            <= S_IDLE;
            pixel_idx        <= '0;
            done_reg         <= 1'b0;
            alu_negative_reg <= 1'b0;
            x5_pending       <= 1'b0;
        end
        else begin
            state      <= next_state;
            done_reg   <= 1'b0;
            x5_pending <= write_done;

            unique case (state)
                S_IDLE: begin
                    if (start && !soft_reset) pixel_idx <= '0;
                end
                S_LATCH: begin
                    input_base  <= rs1_data;   // x1
                    output_base <= rs2_data;   // x2
                end
                S_READ_WAIT: begin
                    if (ready) pixel_reg <= rdata;
                end
                S_ALU: begin
                    alu_negative_reg <= alu_flags.Negative;
                end
                S_WRITE_REQ: begin
                    // Sin guarda: pixel_idx llega a 16384 y x5_pending escribe ese valor.
                    if (write_done)
                        pixel_idx <= pixel_idx + 1'b1;
                end
                S_FINISH: begin
                    done_reg <= 1'b1;
                end
                default: ;
            endcase
        end
    end

    // ============ Salidas de estado ============
    assign busy = (state != S_IDLE) &&
                  (state != S_FINISH) &&
                  (state != S_ABORT) &&
                  ~timeout;

    assign done = done_reg;

endmodule : custom_logic