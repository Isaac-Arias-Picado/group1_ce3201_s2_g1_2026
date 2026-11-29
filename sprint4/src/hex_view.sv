module hex_view #(
    parameter int PC_BITS      = 13,
    parameter int NUMBER_WIDTH = 18,
    parameter int WORD_SHIFT   = 2
) (
    input  logic        show_cpu,
    input  logic [31:0] hex_value,
    input  logic [31:0] pc,
    input  logic [3:0]  state,
    output logic [31:0] value
);

    // Con show_cpu = 1 el numero mostrado es estado * STATE_WEIGHT + PC:
    // los dos digitos altos son el estado de la FSM y los cuatro bajos el PC en bytes.
    // PC_BITS cubre la RAM de instrucciones (8 KB) y NUMBER_WIDTH es el ancho del indice de hex_display.
    localparam int STATE_WEIGHT = 10000;

    logic [PC_BITS-1:0]      pc_bytes;
    logic [NUMBER_WIDTH-1:0] cpu_number;
    logic                    unused_pc_bits;

    assign pc_bytes       = pc[PC_BITS-1:0];
    assign unused_pc_bits = &{1'b0, pc[31:PC_BITS]};
    assign cpu_number     = NUMBER_WIDTH'(state) * NUMBER_WIDTH'(STATE_WEIGHT) + NUMBER_WIDTH'(pc_bytes);

    // hex_display descarta los dos bits bajos del valor (desplazamiento en bytes)
    assign value = show_cpu ? (32'(cpu_number) << WORD_SHIFT) : hex_value;

endmodule : hex_view
