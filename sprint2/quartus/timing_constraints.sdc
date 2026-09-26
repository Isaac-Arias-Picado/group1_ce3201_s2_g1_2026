# Restricciones SDC para datapath puramente combinacional
# Limita la latencia maxima de todos los puertos de entrada a salida a 20 ns

set_max_delay -from [get_ports {SW[*] KEY0}] -to [get_ports {HEX* LEDR[*]}] 20.0