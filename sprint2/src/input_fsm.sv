module input_fsm (
    input  logic        clk,
    input  logic        rst_n,
    input  logic [1:0]  menu,            // SW[7:6]: 2'b00 = menu de carga de nibbles
    input  logic        load_pulse,      // pulso de un ciclo 
    input  logic [3:0]  nibble_in,       // SW[3:0]
    output logic [15:0] assembled_word,  // palabra de 16 bits ensamblada
    output logic        word_ready,      // en alto cuando los 4 nibbles ya se cargaron
    output logic [1:0]  nibble_count     // nibbles cargados hasta ahora (0 a 3), para LEDR[1:0]
);

    localparam logic [1:0] MENU_LOAD = 2'b00;

    // 3=MSB .. 0=LSB
    typedef enum logic [2:0] {
        NIB3 = 3'd0,
        NIB2 = 3'd1,
        NIB1 = 3'd2,
        NIB0 = 3'd3,
        DONE = 3'd4
    } state_t;

    state_t state, next_state;
    logic   capture_en;

    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            state <= NIB3;
        end
        else begin
            state <= next_state;
        end
    end

    always_comb begin
        next_state   = state;
        capture_en   = 1'b0;
        word_ready   = 1'b0;
        nibble_count = 2'd0;

        if (menu != MENU_LOAD) begin
            // Salir del menu de carga reinicia el ensamblaje en curso
            next_state = NIB3;
        end
        else begin
            unique case (state)
                NIB3: begin
                    nibble_count = 2'd0;
                    if (load_pulse) begin
                        capture_en = 1'b1;
                        next_state = NIB2;
                    end
                end
                NIB2: begin
                    nibble_count = 2'd1;
                    if (load_pulse) begin
                        capture_en = 1'b1;
                        next_state = NIB1;
                    end
                end
                NIB1: begin
                    nibble_count = 2'd2;
                    if (load_pulse) begin
                        capture_en = 1'b1;
                        next_state = NIB0;
                    end
                end
                NIB0: begin
                    nibble_count = 2'd3;
                    if (load_pulse) begin
                        capture_en = 1'b1;
                        next_state = DONE;
                    end
                end
                DONE: begin
                    nibble_count = 2'd3;
                    word_ready   = 1'b1;
                end
                default: begin
                    next_state = NIB3;
                end
            endcase
        end
    end

    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            assembled_word <= 16'h0000;
        end
        else if (capture_en) begin
            unique case (state)
                NIB3:    assembled_word[15:12] <= nibble_in;
                NIB2:    assembled_word[11:8]  <= nibble_in;
                NIB1:    assembled_word[7:4]   <= nibble_in;
                NIB0:    assembled_word[3:0]   <= nibble_in;
                default: assembled_word        <= assembled_word;
            endcase
        end
    end

endmodule