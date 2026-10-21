// vjtag_bus_bridge
//
// Puente entre el dominio tck (vJTAG) y el dominio CLOCK_50 (bus interno).
//
// Protocolo de cruce de dominios (request/ack por toggles):
//   tck  : carga addr/wdata/we en registros t_* y cambia req_t.
//          Solo emite una transacción nueva cuando no hay una en vuelo.
//   clk  : sincroniza req_t (3 FF), captura t_* en el flanco de la
//          solicitud y mantiene valid hasta que el bus acepta (bus_ready).
//          Al completar captura bus_rdata y cambia ack_c.
//   tck  : sincroniza ack_c (3 FF); al ver el cambio captura rdata_c y
//          lanza el comando que esté en cola.
//
// Cola de 1 espacio (dominio tck): un comando puede estar en vuelo y otro
// esperando. Un tercero con la cola llena se descarta y jtag_overrun queda
// en 1 (sticky). Con eso no se pierde ningún comando mientras el host no
// mande más de dos seguidos sin que el bus responda.
//
// Escrituras: los datos viajan tck -> clk sin cambiar mientras están en vuelo.
// Lecturas: se disparan al entrar IR = READ (ir_in == 2); el resultado
//           queda en jtag_data_in, que vjtag_interface expone en DR2.
module vjtag_bus_bridge #(
    parameter int AW = 32,  // ancho de dirección vJTAG
    parameter int DW = 32   // ancho de dato vJTAG (<= 32; el bus interno es de 32)
) (
    input  logic          tck,
    input  logic          aclr,       // reset lado tck (activo bajo)
    input  logic          clk,        // CLOCK_50
    input  logic          rst_n,      // reset lado CLOCK_50 (activo bajo)

    // Desde vjtag_interface (dominio tck)
    input  logic [1:0]    ir_in,      // instrucción actual (2 = READ)
    input  logic          jtag_write_toggle,
    input  logic [AW-1:0] jtag_addr,
    input  logic [DW-1:0] jtag_data_out,
    output logic [DW-1:0] jtag_data_in,
    output logic          jtag_overrun,

    // Hacia bus_arbiter (dominio CLOCK_50)
    output logic [31:0]   bus_addr,
    output logic [31:0]   bus_wdata,
    output logic          bus_we,
    output logic          bus_valid,
    input  logic          bus_ready,
    input  logic [31:0]   bus_rdata
);

    localparam logic [1:0]  IR_READ     = 2'd2;
    // Dirección reservada para leer el estado del puente (no se envía al bus).
    // Está fuera del mapa MMIO, así que no choca con ningún subordinate.
    localparam logic [31:0] STATUS_ADDR = 32'hFFFF_FFF0;

    // Ancho interno fijo de 32 bits (zero-extend si DW/AW son menores)
    logic [31:0] tck_addr_w, tck_wdata_w;
    assign tck_addr_w  = 32'(jtag_addr);
    assign tck_wdata_w = 32'(jtag_data_out);

    // Señales cruzadas entre dominios
    logic        req_t;        // dominio tck
    logic        ack_c;        // dominio clk
    logic [31:0] t_addr, t_wdata;
    logic        t_we;
    logic [31:0] rdata_c;      // dominio clk

    // ==========================================
    // Dominio tck
    // ==========================================
    logic        wr_seen_t, rd_seen_t;
    logic [2:0]  ack_sync_t;
    logic        overrun_t;
    logic [31:0] rdata_t;

    // Cola de 1 espacio: comando esperando a que termine el que está en vuelo
    logic        q_valid_t;
    logic [31:0] q_addr_t, q_wdata_t;
    logic        q_we_t;

    wire wr_pulse_t  = jtag_write_toggle ^ wr_seen_t;
    wire status_sel_t = (tck_addr_w == STATUS_ADDR);   // READ de estado: no va al bus
    wire rd_pulse_t  = (ir_in == IR_READ) & ~rd_seen_t & ~status_sel_t;
    wire launch_t    = wr_pulse_t | rd_pulse_t;
    wire busy_t      = req_t ^ ack_sync_t[2];   // hay transacción en vuelo
    wire ack_edge_t  = ack_sync_t[2] ^ ack_sync_t[1];

    always_ff @(posedge tck or negedge aclr) begin
        if (!aclr) begin
            wr_seen_t  <= 1'b0;
            rd_seen_t  <= 1'b0;
            req_t      <= 1'b0;
            ack_sync_t <= '0;
            t_addr     <= '0;
            t_wdata    <= '0;
            t_we       <= 1'b0;
            q_valid_t  <= 1'b0;
            q_addr_t   <= '0;
            q_wdata_t  <= '0;
            q_we_t     <= 1'b0;
            overrun_t  <= 1'b0;
            rdata_t    <= '0;
        end else begin
            wr_seen_t  <= jtag_write_toggle;
            rd_seen_t  <= (ir_in == IR_READ);
            ack_sync_t <= {ack_sync_t[1:0], ack_c};

            if (!busy_t && q_valid_t) begin
                // La transacción en vuelo terminó: lanzar la que estaba en cola
                t_addr    <= q_addr_t;
                t_wdata   <= q_wdata_t;
                t_we      <= q_we_t;
                req_t     <= ~req_t;
                q_valid_t <= 1'b0;

                // Si llegó otro comando en este mismo ciclo, pasa a la cola
                if (launch_t) begin
                    q_valid_t <= 1'b1;
                    q_addr_t  <= tck_addr_w;
                    q_wdata_t <= tck_wdata_w;
                    q_we_t    <= wr_pulse_t;
                end
            end else if (launch_t) begin
                if (!busy_t) begin
                    // Bus libre y cola vacía: emitir directamente
                    t_addr  <= tck_addr_w;
                    t_wdata <= tck_wdata_w;
                    t_we    <= wr_pulse_t;
                    req_t   <= ~req_t;
                end else if (!q_valid_t) begin
                    // Hay una en vuelo: guardar esta en la cola
                    q_valid_t <= 1'b1;
                    q_addr_t  <= tck_addr_w;
                    q_wdata_t <= tck_wdata_w;
                    q_we_t    <= wr_pulse_t;
                end else begin
                    // En vuelo y cola llena: este comando sí se descarta
                    overrun_t <= 1'b1;
                end
            end

            // Al completarse una lectura, capturar el dato (ya estable en rdata_c)
            if (ack_edge_t && !t_we) begin
                rdata_t <= rdata_c;
            end
        end
    end

    // Estado del puente, legible por el host con READ a STATUS_ADDR:
    //   bit 0 = busy       : hay una transacción en vuelo
    //   bit 1 = queue_full : hay un comando en cola (el siguiente se descarta si llega otro)
    //   bit 2 = overrun    : sticky, se perdió al menos un comando (solo reset lo limpia)
    // Regla para el host: escribir solo si queue_full = 0.
    wire [31:0] status_word_t = {29'd0, overrun_t, q_valid_t, busy_t};

    assign jtag_data_in  = status_sel_t ? status_word_t[DW-1:0] : rdata_t[DW-1:0];
    assign jtag_overrun  = overrun_t;

    // ==========================================
    // Dominio CLOCK_50
    // ==========================================
    logic [2:0]  req_sync_c;
    logic [31:0] c_addr, c_wdata;
    logic        c_we, pending;

    wire new_req_c = req_sync_c[2] ^ req_sync_c[1];

    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            req_sync_c <= '0;
            ack_c      <= 1'b0;
            c_addr     <= '0;
            c_wdata    <= '0;
            c_we       <= 1'b0;
            pending    <= 1'b0;
            rdata_c    <= '0;
        end else begin
            req_sync_c <= {req_sync_c[1:0], req_t};

            if (new_req_c) begin
                c_addr  <= t_addr;
                c_wdata <= t_wdata;
                c_we    <= t_we;
                pending <= 1'b1;
            end else if (pending && bus_ready) begin
                // Transacción aceptada por el bus
                pending <= 1'b0;
                ack_c   <= ~ack_c;
                if (!c_we) rdata_c <= bus_rdata;
            end
        end
    end

    assign bus_addr  = c_addr;
    assign bus_wdata = c_wdata;
    assign bus_we    = c_we;
    assign bus_valid = pending;

endmodule : vjtag_bus_bridge
