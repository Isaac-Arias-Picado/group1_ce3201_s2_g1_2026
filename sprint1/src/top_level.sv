module top_level
    import alu_types_pkg::*;
(
    input  logic [9:0] SW,
    input  logic        KEY0,
    output logic [6:0]  HEX0,
    output logic [6:0]  HEX1,
    output logic [6:0]  HEX2,
    output logic [6:0]  HEX3,
    output logic [6:0]  HEX4,
    output logic [6:0]  HEX5,
    output logic [9:0]  LEDR
);

    logic [3:0] sw_ctrl;
    logic [2:0] src0_raw;
    logic [2:0] src1_raw;

    assign sw_ctrl  = SW[9:6];
    assign src1_raw = SW[5:3];
    assign src0_raw = SW[2:0];

    alu_op_t    op;
    logic       modo;
    logic [2:0] src_a_modo_a;
    logic [2:0] src_b_modo_a;
    logic [7:0] operand_8bit;

    ctrl_decoder u_ctrl_decoder (
        .sw_ctrl      (sw_ctrl),
        .src0_raw     (src0_raw),
        .src1_raw     (src1_raw),
        .op           (op),
        .modo         (modo),
        .src_a_modo_a (src_a_modo_a),
        .src_b_modo_a (src_b_modo_a),
        .operand_8bit (operand_8bit)
    );

    logic [2:0] result_a;
    flags_t     flags_a;

    alu #(
        .WIDTH(3)
    ) u_alu_a (
        .src_a  (src_a_modo_a),
        .src_b  (src_b_modo_a),
        .op     (op),
        .result (result_a),
        .flags  (flags_a)
    );

    logic [7:0] const_out;

    const_bank u_const_bank (
        .op        (op),
        .const_out (const_out)
    );

    logic [7:0] result_b;
    flags_t     flags_b;

    alu #(
        .WIDTH(8)
    ) u_alu_b (
        .src_a  (operand_8bit),
        .src_b  (const_out),
        .op     (op),
        .result (result_b),
        .flags  (flags_b)
    );

    logic [0:0][3:0] bcd_src_a_arr;
    logic [0:0][3:0] bcd_src_b_arr;
    logic [0:0][3:0] bcd_result_a_arr;

    bin_to_bcd #(
        .WIDTH(3),
        .NUM_DIGITS(1)
    ) u_bcd_src_a (
        .bin_in  (src_a_modo_a),
        .bcd_out (bcd_src_a_arr)
    );

    bin_to_bcd #(
        .WIDTH(3),
        .NUM_DIGITS(1)
    ) u_bcd_src_b (
        .bin_in  (src_b_modo_a),
        .bcd_out (bcd_src_b_arr)
    );

    bin_to_bcd #(
        .WIDTH(3),
        .NUM_DIGITS(1)
    ) u_bcd_result_a (
        .bin_in  (result_a),
        .bcd_out (bcd_result_a_arr)
    );

    logic [2:0][3:0] bcd_operand;
    logic [2:0][3:0] bcd_const;
    logic [2:0][3:0] bcd_result_b;

    bin_to_bcd #(
        .WIDTH(8),
        .NUM_DIGITS(3)
    ) u_bcd_operand (
        .bin_in  (operand_8bit),
        .bcd_out (bcd_operand)
    );

    bin_to_bcd #(
        .WIDTH(8),
        .NUM_DIGITS(3)
    ) u_bcd_const (
        .bin_in  (const_out),
        .bcd_out (bcd_const)
    );

    bin_to_bcd #(
        .WIDTH(8),
        .NUM_DIGITS(3)
    ) u_bcd_result_b (
        .bin_in  (result_b),
        .bcd_out (bcd_result_b)
    );

    logic [5:0][6:0] hex_array;

    display_mux u_display_mux (
        .modo         (modo),
        .key0         (KEY0),
        .op           (op),
        .bcd_src_a    (bcd_src_a_arr[0]),
        .bcd_src_b    (bcd_src_b_arr[0]),
        .bcd_result_a (bcd_result_a_arr[0]),
        .flags_a      (flags_a),
        .bcd_operand  (bcd_operand),
        .bcd_const    (bcd_const),
        .bcd_result_b (bcd_result_b),
        .flags_b      (flags_b),
        .hex_out      (hex_array),
        .ledr_out     (LEDR)
    );

    assign HEX0 = hex_array[0];
    assign HEX1 = hex_array[1];
    assign HEX2 = hex_array[2];
    assign HEX3 = hex_array[3];
    assign HEX4 = hex_array[4];
    assign HEX5 = hex_array[5];

endmodule
