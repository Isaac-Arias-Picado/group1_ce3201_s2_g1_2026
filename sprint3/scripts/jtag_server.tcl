# jtag_server.tcl
##############################################################################################
############################# Basic vJTAG Interface ##########################################
##############################################################################################

set VJTAG_DATA_WIDTH 8
set TARGET_DEVICE "@2"

if {$argc > 0} {
    set arg1 [lindex $argv 0]
    if {[string is integer -strict $arg1] && $arg1 > 0} {
        set VJTAG_DATA_WIDTH $arg1
    }
}

if {$argc > 1} {
    set TARGET_DEVICE [lindex $argv 1]
}

global usbblaster_name
global test_device
set test_device ""
set usbblaster_name ""

foreach hardware_name [get_hardware_names] {
    if { [string match "*USB*" $hardware_name] } {
        set usbblaster_name $hardware_name
        foreach device_name [get_device_names -hardware_name $usbblaster_name] {
            if { [string match "*${TARGET_DEVICE}*" $device_name] } { 
                set test_device $device_name
                puts "|INFO| Selected device: $test_device"
            }
        }
    }
}

if {$test_device == ""} {
    puts "|ERROR| Target device matching '*${TARGET_DEVICE}*' not found."
    puts "|INFO| Available devices on the chain:"
    if {$usbblaster_name != ""} {
        foreach device_name [get_device_names -hardware_name $usbblaster_name] {
            puts "       - $device_name"
        }
    } else {
        puts "       No USB-Blaster hardware detected."
    }
    puts "|FATAL| Server aborting."
    exit 1
}

proc openport {} {
    global usbblaster_name
    global test_device
    open_device -hardware_name $usbblaster_name -device_name $test_device
}

proc closeport {} {
    catch {device_unlock}
    catch {close_device}
}

proc transmit_to_fpga {bin_addr bin_data} {
    global VJTAG_DATA_WIDTH 
    set ADDR_WIDTH 32
    openport
    device_lock -timeout 10000
    
    puts "|INFO| Setting Address to $bin_addr"
    device_virtual_ir_shift -instance_index 0 -ir_value 3 -no_captured_ir_value
    device_virtual_dr_shift -dr_value $bin_addr -instance_index 0 -length $ADDR_WIDTH -no_captured_dr_value
    
    puts "|INFO| Sending $VJTAG_DATA_WIDTH-bit Value $bin_data to FPGA (DR1)"
    device_virtual_ir_shift -instance_index 0 -ir_value 1 -no_captured_ir_value
    device_virtual_dr_shift -dr_value $bin_data -instance_index 0 -length $VJTAG_DATA_WIDTH -no_captured_dr_value
    device_virtual_ir_shift -instance_index 0 -ir_value 0 -no_captured_ir_value
    closeport
}

proc read_from_fpga {bin_addr} {
    global VJTAG_DATA_WIDTH 
    set ADDR_WIDTH 32
    openport
    device_lock -timeout 10000
    
    puts "|INFO| Setting Address to $bin_addr"
    device_virtual_ir_shift -instance_index 0 -ir_value 3 -no_captured_ir_value
    device_virtual_dr_shift -dr_value $bin_addr -instance_index 0 -length $ADDR_WIDTH -no_captured_dr_value
    
    puts "|INFO| Reading $VJTAG_DATA_WIDTH-bit Value from FPGA (DR2)"
    device_virtual_ir_shift -instance_index 0 -ir_value 2 -no_captured_ir_value
    set tdo_hex_value [device_virtual_dr_shift -instance_index 0 -length $VJTAG_DATA_WIDTH -value_in_hex]
    device_virtual_ir_shift -instance_index 0 -ir_value 0 -no_captured_ir_value
    closeport
    
    puts "|INFO| Read $VJTAG_DATA_WIDTH-bit Hex Value '$tdo_hex_value' from FPGA"
    return "$tdo_hex_value\n"
}

proc Start_Server {port_num} { 
    set s [socket -server ConnAccept $port_num]
    puts "Started Socket Server on port - $port_num"
    vwait forever
}

proc ConnAccept {sock addr client_port} { 
    global conn
    puts "Accept $sock from $addr port $client_port"
    set conn(addr,$sock) [list $addr $client_port]
    fconfigure $sock -buffering line
    fileevent $sock readable [list IncomingData $sock]
}

proc IncomingData {sock} {
    global conn
    global VJTAG_DATA_WIDTH 
    if {[eof $sock] || [catch {gets $sock line}]} {
        close $sock
        puts "Close $conn(addr,$sock)"
        unset conn(addr,$sock)
    } else {
        set trimmed_line [string trim $line]
        puts "|DEBUG| Received command: '$trimmed_line'"
        
        if {[string match "READ *" $trimmed_line]} {
            set bin_addr [lindex [split $trimmed_line " "] 1]
            set response [read_from_fpga $bin_addr]
            puts -nonewline $sock $response
            flush $sock
            puts "|DEBUG| Sent read response: [string trim $response]"
        } elseif {[string match "WRITE *" $trimmed_line]} {
            set bin_addr [lindex [split $trimmed_line " "] 1]
            set bin_data [lindex [split $trimmed_line " "] 2]
            transmit_to_fpga $bin_addr $bin_data
            puts "|DEBUG| Executed write command for addr $bin_addr"
        } else {
            puts "|WARNING| Received unknown command or invalid data format: '$trimmed_line'."
        }
    }
}

set server_port_number 2540
Start_Server $server_port_number