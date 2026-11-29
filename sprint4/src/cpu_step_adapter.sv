// Adapta un bus del CPU, que puede avanzar paso a paso, al bus del sistema,
// que corre siempre a 50 MHz.
//
// cpu_ce = 1 indica que el CPU recibe un flanco de reloj en el flanco actual
// de clk. Si el bus responde en un ciclo sin flanco del CPU, la respuesta se
// guarda, la peticion se retira del bus y ready/rdata se mantienen hasta que
// el CPU los consume. Con cpu_ce = 1 fijo (modo automatico) las senales pasan
// sin cambios.
module cpu_step_adapter #(
    parameter int DATA_W = 32
) (
    input  logic              clk,
    input  logic              cpu_reset,   // reset del CPU: descarta la respuesta guardada
    input  logic              cpu_ce,

    // Lado CPU
    input  logic              cpu_valid,
    output logic              cpu_ready,
    output logic [DATA_W-1:0] cpu_rdata,

    // Lado arbitro
    output logic              bus_valid,
    input  logic              bus_ready,
    input  logic [DATA_W-1:0] bus_rdata
);

    logic              done_q;
    logic [DATA_W-1:0] rdata_q;
    logic              capture;

    assign capture = bus_valid & bus_ready & ~cpu_ce;

    always_ff @(posedge clk or posedge cpu_reset) begin
        if (cpu_reset)    done_q <= 1'b0;
        else if (cpu_ce)  done_q <= 1'b0;
        else if (capture) done_q <= 1'b1;
    end

    always_ff @(posedge clk or posedge cpu_reset) begin
        if (cpu_reset)    rdata_q <= '0;
        else if (capture) rdata_q <= bus_rdata;
    end

    assign bus_valid = cpu_valid & ~done_q;
    assign cpu_ready = done_q | bus_ready;
    assign cpu_rdata = done_q ? rdata_q : bus_rdata;

endmodule : cpu_step_adapter
