module exec_fsm (
    input  logic       clk,
    input  logic       rst_n,
    input  logic [1:0] menu,          // SW[7:6]: 2'b11 = menu de Ejecucion
    input  logic       step_mode,     // KEY[3] sincronizado: 0=continuo (50 MHz), 1=paso a paso
    input  logic       step_pulse,    // pulso de un ciclo desde edge_detector(KEY[1])
    output logic       write_enable,  // pulso de escritura sincrona hacia register_bank (dura 1 ciclo)
    output logic [1:0] state_code     // estado codificado, para telemetria en LEDR[3:2]
);

    localparam logic [1:0] MENU_EXEC = 2'b11;

    typedef enum logic [1:0] {
        IDLE    = 2'b00,  // fuera del menu de ejecucion, sin actividad
        COMPUTE = 2'b01,  // operandos/opcode ya estables, ALU calculando (combinacional)
        WRITE   = 2'b10,  // se confirma la escritura sincrona en rd
        DONE    = 2'b11   // ciclo completado, esperando el siguiente avance
    } state_t;

    state_t state, next_state;
    logic   advance;

    // El avance depende del modo: en automatico se mueve cada flanco de
    // clk (50 MHz libre); en modo paso a paso solo avanza con el pulso sincronizado de KEY[1].
    assign advance = step_mode ? step_pulse : 1'b1;

    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            state <= IDLE;
        end
        else begin
            state <= next_state;
        end
    end

    always_comb begin
        next_state   = state;
        write_enable = 1'b0;
        state_code   = state;

        if (menu != MENU_EXEC) begin
            // Fuera del menu de ejecucion la FSM se mantiene en reposo
            next_state = IDLE;
        end
        else begin
            unique case (state)
                IDLE: begin
                    if (advance) begin
                        next_state = COMPUTE;
                    end
                end
                COMPUTE: begin
                    if (advance) begin
                        next_state = WRITE;
                    end
                end
                WRITE: begin
                    write_enable = 1'b1;
                    if (advance) begin
                        next_state = DONE;
                    end
                end
                DONE: begin
                    if (advance) begin
                        next_state = COMPUTE;
                    end
                end
                default: begin
                    next_state = IDLE;
                end
            endcase
        end
    end

endmodule