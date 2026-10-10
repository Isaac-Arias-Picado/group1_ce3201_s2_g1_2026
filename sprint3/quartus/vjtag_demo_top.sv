`default_nettype none

module vjtag_demo_top (
    input  wire        CLOCK_50,
    output logic [9:0] LEDR,
    input  wire  [3:0] KEY,
    input  wire  [9:0] SW,
    output logic [6:0] HEX0,
    output logic [6:0] HEX1,
    output logic [6:0] HEX2,
    output logic [6:0] HEX3
);

localparam int DW = 16;
localparam int AW = 32;
localparam int NUM_DIGITS = 4;

wire clk;
wire resetn;
wire configure;
wire up;
wire down;
wire ready;
wire [15:0] bcd_out;
wire [15:0] bin_in;

wire tdi;
wire tdo;              
wire [1:0] ir_in;
wire virtual_state_cdr;
wire virtual_state_sdr;
wire virtual_state_udr;
wire tck;              

wire [(DW-1):0] jtag_data;
wire [(AW-1):0] jtag_addr;
wire [(DW-1):0] debug_dr2_out;
logic [(DW-1):0] counter;
logic [(DW-1):0] scratchpad;
logic [(DW-1):0] jtag_read_mux;

wire jtag_write_toggle;
logic [2:0] we_sync;
wire jtag_we;

logic [25:0] divider;
logic pulse_1hz;

logic up_prev;
logic down_prev;
logic up_pulse;
logic down_pulse;

assign bin_in = counter;
assign clk = CLOCK_50;
assign resetn = KEY[0];
assign configure = ~KEY[1];
assign up = ~KEY[2];
assign down = ~KEY[3];

assign {LEDR[9], LEDR[8]} = ir_in;
assign LEDR[0] = pulse_1hz;
assign LEDR[7:1] = debug_dr2_out[7:1];

assign up_pulse = up & ~up_prev;
assign down_pulse = down & ~down_prev;

assign jtag_we = we_sync[2] ^ we_sync[1];

always_comb begin
    case(jtag_addr)
        32'h0000_0000: begin
            jtag_read_mux = counter;
        end
        32'h0000_0004: begin
            jtag_read_mux = scratchpad;
        end
        32'h0000_0008: begin
            jtag_read_mux = {6'd0, SW};
        end
        default: begin
            jtag_read_mux = 16'hDEAD;
        end
    endcase
end

bin2bcd_decoder_double_dabble #(
    .BIN_WIDTH(DW), 
    .NUM_DIGITS(NUM_DIGITS)
) u_bin2bcd_decoder (
    .bin_in(bin_in), 
    .bcd_out(bcd_out)
);
                                  
vjtag u_vjtag (
    .tdi                (tdi),
    .tdo                (tdo),
    .ir_in              (ir_in),
    .ir_out             (),
    .virtual_state_cdr  (virtual_state_cdr),
    .virtual_state_sdr  (virtual_state_sdr),
    .virtual_state_e1dr (),
    .virtual_state_pdr  (),
    .virtual_state_e2dr (),
    .virtual_state_udr  (virtual_state_udr),
    .virtual_state_cir  (),
    .virtual_state_uir  (),
    .tck                (tck)
);

vjtag_interface #(
    .AW(AW), 
    .DW(DW)
) u_vjtag_interface (
    .tck(tck),
    .tdi(tdi),
    .aclr(resetn),
    .ir_in(ir_in),
    .v_sdr(virtual_state_sdr),
    .v_cdr(virtual_state_cdr),
    .udr(virtual_state_udr),
    .addr_out(jtag_addr),
    .data_out(jtag_data),
    .data_in(jtag_read_mux),
    .tdo(tdo),
    .debug_dr1(),
    .debug_dr2(debug_dr2_out),
    .jtag_write_toggle(jtag_write_toggle)
);

bcd2seven_seg_decoder u_bcd2seven_seg_0(
    bcd_out[3:0], 
    HEX0
);

bcd2seven_seg_decoder u_bcd2seven_seg_1(
    bcd_out[7:4], 
    HEX1
);

bcd2seven_seg_decoder u_bcd2seven_seg_2(
    bcd_out[11:8], 
    HEX2
);

bcd2seven_seg_decoder u_bcd2seven_seg_3(
    bcd_out[15:12], 
    HEX3
);

always_ff @(posedge clk or negedge resetn) begin
    if(!resetn) begin
        up_prev <= 1'b0;
        down_prev <= 1'b0;
    end
    else begin
        up_prev <= up;
        down_prev <= down;
    end
end

always_ff @(posedge clk or negedge resetn) begin
    if(!resetn) begin
        divider <= 26'd0;
        pulse_1hz <= 1'b0;
    end
    else begin
        if(divider == 50_000_000-1) begin
            divider <= 26'd0;
            pulse_1hz <= 1'b1;
        end
        else begin
            divider <= divider + 1'b1;
            pulse_1hz <= 1'b0;
        end
    end
end

always_ff @(posedge clk or negedge resetn) begin
    if(!resetn) begin
        we_sync <= 3'b000;
    end 
    else begin
        we_sync <= {we_sync[1:0], jtag_write_toggle};
    end
end



always_ff @(posedge clk or negedge resetn) begin
    if(!resetn) begin
        scratchpad <= '0;
    end
    else if (jtag_we && (jtag_addr == 32'h0000_0004)) begin
        scratchpad <= jtag_data;
    end
end

always_ff @(posedge clk or negedge resetn) begin
    if(!resetn) begin
        counter <= '0;
    end
    else begin
        if(configure) begin
            counter <= jtag_data;
        end
        else if(up_pulse) begin
            counter <= counter + 1'b1;
        end
        else if(down_pulse) begin
            counter <= counter - 1'b1;
        end
        else if(pulse_1hz & SW[0]) begin
            counter <= counter + 1'b1;
        end
    end
end
endmodule
