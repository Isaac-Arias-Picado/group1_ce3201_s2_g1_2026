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

    localparam logic [2:0] CREG_CTRL      = 3'd0;
    localparam logic [2:0] CREG_STATUS    = 3'd1;
    localparam logic [2:0] CREG_THRESHOLD = 3'd3;
    localparam logic [2:0] CREG_IMG_SIZE  = 3'd4;

    localparam int CTRL_START_BIT      = 0;
    localparam int CTRL_SOFT_RESET_BIT = 1;

    localparam int STATUS_BUSY_BIT = 0;
    localparam int STATUS_DONE_BIT = 1;
endpackage
