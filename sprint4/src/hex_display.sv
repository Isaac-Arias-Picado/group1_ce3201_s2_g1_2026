module hex_display #(
    parameter int DIGITS     = 6,
    parameter int INDEX_BITS = 18,
    parameter int WORD_SHIFT = 2
) (
    input  logic [31:0]          value,
    output logic [DIGITS*7-1:0]  segments
);

    localparam int BCD_WIDTH   = 4;
    localparam int SEG_WIDTH   = 7;
    localparam int BCD_BITS    = DIGITS * BCD_WIDTH;
    localparam logic [BCD_WIDTH-1:0] ADD3_LIMIT = 4'd5;
    localparam logic [BCD_WIDTH-1:0] ADD3_VALUE = 4'd3;

    // Segmentos activo bajo, orden {g, f, e, d, c, b, a}
    localparam logic [SEG_WIDTH-1:0] SEG_0   = 7'b100_0000;
    localparam logic [SEG_WIDTH-1:0] SEG_1   = 7'b111_1001;
    localparam logic [SEG_WIDTH-1:0] SEG_2   = 7'b010_0100;
    localparam logic [SEG_WIDTH-1:0] SEG_3   = 7'b011_0000;
    localparam logic [SEG_WIDTH-1:0] SEG_4   = 7'b001_1001;
    localparam logic [SEG_WIDTH-1:0] SEG_5   = 7'b001_0010;
    localparam logic [SEG_WIDTH-1:0] SEG_6   = 7'b000_0010;
    localparam logic [SEG_WIDTH-1:0] SEG_7   = 7'b111_1000;
    localparam logic [SEG_WIDTH-1:0] SEG_8   = 7'b000_0000;
    localparam logic [SEG_WIDTH-1:0] SEG_9   = 7'b001_0000;
    localparam logic [SEG_WIDTH-1:0] SEG_OFF = 7'b111_1111;

    // El registro HEX guarda el desplazamiento en bytes; el indice de palabra
    // es ese valor sin los dos bits bajos
    logic [INDEX_BITS-1:0] index;
    logic [BCD_BITS-1:0]   bcd;

    assign index = value[WORD_SHIFT +: INDEX_BITS];

    logic unused_value_bits;

    assign unused_value_bits = &{1'b0, value[31:WORD_SHIFT+INDEX_BITS], value[WORD_SHIFT-1:0]};

    // Conversion binario a BCD por desplazamiento y suma de 3
    always_comb begin
        bcd = '0;
        for (int bit_idx = INDEX_BITS - 1; bit_idx >= 0; bit_idx--) begin
            for (int digit = 0; digit < DIGITS; digit++) begin
                if (bcd[digit*BCD_WIDTH +: BCD_WIDTH] >= ADD3_LIMIT) begin
                    bcd[digit*BCD_WIDTH +: BCD_WIDTH] = bcd[digit*BCD_WIDTH +: BCD_WIDTH] + ADD3_VALUE;
                end
            end
            bcd = {bcd[BCD_BITS-2:0], index[bit_idx]};
        end
    end

    always_comb begin
        for (int digit = 0; digit < DIGITS; digit++) begin
            case (bcd[digit*BCD_WIDTH +: BCD_WIDTH])
                4'd0:    segments[digit*SEG_WIDTH +: SEG_WIDTH] = SEG_0;
                4'd1:    segments[digit*SEG_WIDTH +: SEG_WIDTH] = SEG_1;
                4'd2:    segments[digit*SEG_WIDTH +: SEG_WIDTH] = SEG_2;
                4'd3:    segments[digit*SEG_WIDTH +: SEG_WIDTH] = SEG_3;
                4'd4:    segments[digit*SEG_WIDTH +: SEG_WIDTH] = SEG_4;
                4'd5:    segments[digit*SEG_WIDTH +: SEG_WIDTH] = SEG_5;
                4'd6:    segments[digit*SEG_WIDTH +: SEG_WIDTH] = SEG_6;
                4'd7:    segments[digit*SEG_WIDTH +: SEG_WIDTH] = SEG_7;
                4'd8:    segments[digit*SEG_WIDTH +: SEG_WIDTH] = SEG_8;
                4'd9:    segments[digit*SEG_WIDTH +: SEG_WIDTH] = SEG_9;
                default: segments[digit*SEG_WIDTH +: SEG_WIDTH] = SEG_OFF;
            endcase
        end
    end

endmodule : hex_display
