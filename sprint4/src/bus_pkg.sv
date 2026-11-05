package bus_pkg;
    typedef enum logic [1:0] { 
        MGR_VJTAG = 2'd0,
        MGR_FETCH = 2'd1,
        MGR_DATA = 2'd2,
        MGR_NONE = 2'd3
     } mgr_id_t;
endpackage
