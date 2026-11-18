module altclkctrl #(
    parameter string clock_type = "Auto",
    parameter string ena_register_mode = "falling edge",
    parameter string implement_in_les = "OFF",
    parameter string intended_device_family = "Cyclone V",
    parameter int    number_of_clocks = 1,
    parameter string use_glitch_free_switch_over_implementation = "OFF",
    parameter int    width_clkselect = 2
) (
    input  logic [3:0] inclk,
    input  logic [1:0] clkselect,
    input  logic       ena,
    output logic       outclk
);

    logic ena_reg;

    initial begin
        ena_reg = 1'b0;
    end

    always_ff @(negedge inclk[0]) begin
        ena_reg <= ena;
    end

    assign outclk = inclk[0] & ena_reg;

endmodule : altclkctrl
