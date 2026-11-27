module step_clock (
    input  logic clk_50,
    input  logic rst_n,
    input  logic mode_step,
    input  logic step_n,
    output logic cpu_clk,
    output logic cpu_ce      // 1: cpu_clk tiene flanco en el flanco actual de clk_50
);

    logic mode_sync;
    logic step_sync;
    logic step_pulse;
    logic advance;

    sync_double_flop u_sync_mode (
        .clk(clk_50),
        .rst_n(rst_n),
        .async_in(mode_step),
        .sync_out(mode_sync)
    );

    sync_double_flop u_sync_step (
        .clk(clk_50),
        .rst_n(rst_n),
        .async_in(~step_n),
        .sync_out(step_sync)
    );

    edge_detector u_edge_step (
        .clk(clk_50),
        .rst_n(rst_n),
        .sync_in(step_sync),
        .pulse_out(step_pulse)
    );

    assign advance = mode_sync ? step_pulse : 1'b1;
    assign cpu_ce  = advance;

    altclkctrl #(
        .clock_type("Global Clock"),
        .ena_register_mode("falling edge"),
        .implement_in_les("OFF"),
        .intended_device_family("Cyclone V"),
        .number_of_clocks(1),
        .use_glitch_free_switch_over_implementation("OFF"),
        .width_clkselect(2)
    ) u_clkctrl (
        .inclk({3'b000, clk_50}),
        .clkselect(2'b00),
        .ena(advance),
        .outclk(cpu_clk)
    );

endmodule : step_clock
