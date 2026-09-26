module top_level
    import alu_types_pkg::*;
(
    input  logic        CLOCK_50,
// verilator lint_off UNUSEDSIGNAL
    input  logic [9:0]  SW,
// verilator lint_on UNUSEDSIGNAL
    input  logic [3:0]  KEY,
    
    output logic [6:0]  HEX0,
    output logic [6:0]  HEX1,
    output logic [6:0]  HEX2,
    output logic [6:0]  HEX3,
    output logic [6:0]  HEX4,
    output logic [6:0]  HEX5,
    output logic [9:0]  LEDR
);

    
    logic sync_key0, sync_key1, sync_key2, sync_key3;
    logic pulse_key1, pulse_key2;
    logic rst_n;  // Reset sincronizado (activo bajo)

    
    logic [1:0]  rd;
    logic [1:0]  rs1;
    logic [1:0]  rs2;
    alu_op_t     opcode;
    
    logic [15:0] read_data1;
    logic [15:0] read_data2;
    logic        write_enable;
    logic [15:0] write_data;
    
    logic [15:0] alu_result;
    flags_t      alu_flags;

    logic [15:0] assembled_word;
    logic word_ready;
    logic [1:0] nibble_count;
    
    logic exec_write_enable;
    logic [1:0] exec_state_code;

    logic sign_bit;
    logic [15:0] magnitude;
    logic [4:0][3:0] bcd_digits;

    logic [15:0] display_value;
    logic [1:0] menu_sync;

    // KEY[0]: Reset
    sync_double_flop u_sync_key0 (
        .clk      (CLOCK_50),
        .rst_n    (1'b1),
        .async_in (~KEY[0]),
        .sync_out (sync_key0)
    );
    
    reset_bridge u_reset_bridge (
        .clk       (CLOCK_50),
        .async_rst (sync_key0),
        .rst_n     (rst_n)
    );
    
    // KEY[1]: Stepping (activo bajo)
    sync_double_flop u_sync_key1 (
        .clk      (CLOCK_50),
        .rst_n    (rst_n),
        .async_in (~KEY[1]),
        .sync_out (sync_key1)
    );
    
    edge_detector u_edge_key1 (
        .clk       (CLOCK_50),
        .rst_n     (rst_n),
        .sync_in   (sync_key1),
        .pulse_out (pulse_key1)
    );
    
    // KEY[2]: Load (activo bajo)
    sync_double_flop u_sync_key2 (
        .clk      (CLOCK_50),
        .rst_n    (rst_n),
        .async_in (~KEY[2]),
        .sync_out (sync_key2)
    );
    
    edge_detector u_edge_key2 (
        .clk       (CLOCK_50),
        .rst_n     (rst_n),
        .sync_in   (sync_key2),
        .pulse_out (pulse_key2)
    );
    
    // KEY[3]: Modo Stepping (activo bajo)
    sync_double_flop u_sync_key3 (
        .clk      (CLOCK_50),
        .rst_n    (rst_n),
        .async_in (~KEY[3]),
        .sync_out (sync_key3)
    );

    
    always_ff @(posedge CLOCK_50 or negedge rst_n) begin
    if (!rst_n) begin
        rd     <= 2'b00;
        rs1    <= 2'b00;
        rs2    <= 2'b00;
        opcode <= ADD;
    end
    else if (pulse_key2) begin
        unique case (menu_sync)
            2'b01: begin
                rd  <= SW[5:4];
                rs1 <= SW[3:2];
                rs2 <= SW[1:0];
            end
            2'b10: begin
                unique case (SW[2:0])
                    3'b000:  opcode <= ADD;
                    3'b001:  opcode <= SUB;
                    3'b010:  opcode <= AND;
                    3'b011:  opcode <= OR;
                    3'b100:  opcode <= XOR;
                    3'b101:  opcode <= SLL;
                    3'b110:  opcode <= SRL;
                    3'b111:  opcode <= SRA;
                    default: opcode <= ADD;
                endcase
            end
            default: ;
        endcase
    end
    end

    always_ff @(posedge CLOCK_50 or negedge rst_n) begin
    if (!rst_n) begin
        menu_sync <= 2'b00;
    end
    else begin
        menu_sync <= SW[7:6];
    end
    end

    input_fsm u_input_fsm (
    .clk            (CLOCK_50),
    .rst_n          (rst_n),
    .menu           (menu_sync),
    .load_pulse     (pulse_key2),
    .nibble_in      (SW[3:0]),
    .assembled_word (assembled_word),
    .word_ready     (word_ready),
    .nibble_count   (nibble_count)
    );

    exec_fsm u_exec_fsm (
    .clk          (CLOCK_50),
    .rst_n        (rst_n),
    .menu         (menu_sync),
    .step_mode    (sync_key3),
    .step_pulse   (pulse_key1),
    .write_enable (exec_write_enable),
    .state_code   (exec_state_code)
    );

    always_comb begin
    write_enable = 1'b0;
    write_data   = 16'h0000;

    unique case (menu_sync)
        2'b00: begin
            write_enable = word_ready;
            write_data   = assembled_word;
        end
        2'b11: begin
            write_enable = exec_write_enable;
            write_data   = alu_result;
        end
        default: ;
    endcase
    end
    
    register_bank u_register_bank (
        .clk          (CLOCK_50),
        .rst_n        (rst_n),     
        .write_enable (write_enable),
        .rd           (rd),
        .rs1          (rs1),
        .rs2          (rs2),
        .write_data   (write_data),
        .read_data1   (read_data1),
        .read_data2   (read_data2)
    );
    
    alu #(
        .WIDTH(16)
    ) u_alu (
        .src_a  (read_data1),
        .src_b  (read_data2),
        .op     (opcode),
        .result (alu_result),
        .flags  (alu_flags)
    );

    always_ff @(posedge CLOCK_50 or negedge rst_n) begin
    if (!rst_n) begin
        display_value <= 16'h0000;
    end
    else if (exec_write_enable) begin
        display_value <= alu_result;
    end
    end
    
    assign LEDR[7]    = alu_flags.Negative;
    assign LEDR[6]    = alu_flags.Zero;
    assign LEDR[5]    = alu_flags.Carry;
    assign LEDR[4]    = alu_flags.Overflow;
    assign LEDR[3:2] = exec_state_code;
    assign LEDR[1:0] = nibble_count;
    assign LEDR[9] = sync_key3;
    assign LEDR[8] = 1'b0;

    assign sign_bit = display_value[15];
    assign magnitude = sign_bit ? (-display_value) : display_value;
    
    bin_to_bcd #(
        .WIDTH(16),
        .NUM_DIGITS(5)
    ) u_bcd_display (
        .bin_in  (magnitude),
        .bcd_out (bcd_digits)
    );
    
    seg7_decoder u_seg7_0 (
        .bcd_digit (bcd_digits[0]),
        .blank(1'b0),
        .seg_out   (HEX0)
    );
    
    seg7_decoder u_seg7_1 (
        .bcd_digit (bcd_digits[1]),
        .blank (1'b0),
        .seg_out   (HEX1)
    );
    
    seg7_decoder u_seg7_2 (
        .bcd_digit (bcd_digits[2]),
        .blank (1'b0),
        .seg_out   (HEX2)
    );
    
    seg7_decoder u_seg7_3 (
        .bcd_digit (bcd_digits[3]),
        .blank (1'b0),
        .seg_out   (HEX3)
    );
    
    seg7_decoder u_seg7_4 (
        .bcd_digit (bcd_digits[4]),
        .blank (1'b0),
        .seg_out   (HEX4)
    );
    
    assign HEX5 = sign_bit ? 7'b0111111 : 7'b1111111;

endmodule