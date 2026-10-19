module vjtag_bus_bridge (
    input  logic        tck,
    input  logic        aclr,       // Reset del lado tck (activo bajo)
    input  logic        clk,
    input  logic        rst_n,      // Reset del lado 50MHz (activo bajo)

    // Desde vjtag_interface (dominio tck)
    input  logic        jtag_write_toggle,
    input  logic [31:0] jtag_addr,
    input  logic [31:0] jtag_data_out,
    output logic [31:0] jtag_data_in,

    // Hacia bus_arbiter (dominio CLOCK_50)
    output logic [31:0] bus_addr,
    output logic [31:0] bus_wdata,
    output logic        bus_we,
    output logic        bus_valid,
    input  logic        bus_ready,
    input  logic [31:0] bus_rdata
);

    // 1. Sincronizador de 3 FF para el toggle de escritura
    logic [2:0] we_sync;
    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) we_sync <= 3'b000;
        else        we_sync <= {we_sync[1:0], jtag_write_toggle};
    end
    
    // Pulso de 1 ciclo en CLOCK_50 que indica que hay un write
    wire write_pulse = we_sync[2] ^ we_sync[1];

    // 2. Lógica para capturar el write y hablar con el bus
    logic [31:0] addr_reg, wdata_reg;
    logic        we_reg, valid_reg;

    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            addr_reg  <= '0;
            wdata_reg <= '0;
            we_reg    <= 1'b0;
            valid_reg <= 1'b0;
        end else begin
            if (write_pulse && !valid_reg) begin
                // Capturamos el write que viene del dominio tck
                addr_reg  <= jtag_addr;
                wdata_reg <= jtag_data_out;
                we_reg    <= 1'b1;
                valid_reg <= 1'b1;
            end else if (bus_ready) begin
                // Transacción completada
                valid_reg <= 1'b0;
                we_reg    <= 1'b0;
            end
        end
    end

    // Salidas hacia el bus_arbiter
    assign bus_addr  = addr_reg;
    assign bus_wdata = wdata_reg;
    assign bus_we    = we_reg;
    assign bus_valid = valid_reg;

    // 3. Lógica de lectura (Mux directo)
    assign jtag_data_in = bus_rdata;

endmodule