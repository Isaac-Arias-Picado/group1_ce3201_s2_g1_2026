package bus_pkg;
    typedef enum logic [1:0] {
        MGR_VJTAG = 2'd0,
        MGR_FETCH = 2'd1,
        MGR_DATA = 2'd2,
        MGR_NONE = 2'd3
     } mgr_id_t;

    localparam int MMIO_CTRL_ADDR_BITS = 5;

    localparam int MMIO_IMEM_WORDS = 2048;
    localparam int MMIO_IMG_WORDS  = 16384;
    localparam int MMIO_HIST_BINS  = 256;

    localparam int MMIO_WORD_BYTES     = 4;
    localparam int MMIO_WORD_ADDR_LSB  = $clog2(MMIO_WORD_BYTES);
    localparam int MMIO_IMEM_ADDR_BITS = $clog2(MMIO_IMEM_WORDS * MMIO_WORD_BYTES);
    localparam int MMIO_IMG_ADDR_BITS  = $clog2(MMIO_IMG_WORDS * MMIO_WORD_BYTES);
    localparam int MMIO_HIST_ADDR_BITS = $clog2(MMIO_HIST_BINS * MMIO_WORD_BYTES);
    localparam int LEDR_WIDTH          = 10;

    localparam logic [31:0] IMEM_BASE    = 32'h0000_0000;
    localparam logic [31:0] IMG_IN_BASE  = 32'h0001_0000;
    localparam logic [31:0] IMG_OUT_BASE = 32'h0002_0000;
    localparam logic [31:0] HIST_BASE    = 32'h0003_0000;
    localparam logic [31:0] LEDR_ADDR    = 32'h0004_0000;
    localparam logic [31:0] HEX_ADDR     = 32'h0004_0004;
    localparam logic [31:0] CTRL_BASE    = 32'h0005_0000;

    // Un acceso pertenece a una region alineada de 2**addr_bits bytes
    // cuando coincide con la base en los bits superiores.
    function automatic logic region_hit(input logic [31:0] addr,
                                        input logic [31:0] base,
                                        input int          addr_bits);
        return (addr >> addr_bits) == (base >> addr_bits);
    endfunction

    localparam logic [2:0] CREG_CTRL     = 3'd0;
    localparam logic [2:0] CREG_STATUS    = 3'd1;
    localparam logic [2:0] CREG_THRESHOLD = 3'd3;
    localparam logic [2:0] CREG_IMG_SIZE  = 3'd4;

    localparam int CTRL_START_BIT      = 0;
    localparam int CTRL_SOFT_RESET_BIT = 1;

    localparam int STATUS_BUSY_BIT = 0;
    localparam int STATUS_DONE_BIT = 1;
endpackage
