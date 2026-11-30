# Inicio de la ejecucion 1: start, primer fetch y primer acceso a datos.
# Uso (desde sprint4/tests/sv): vsim -view system_top.wlf -do wave_marcas_inicio.do
do wave_system_top.do

WaveRestoreCursors \
    {{start} {10830 ns} 0} \
    {{handshake fetch} {10850 ns} 0} \
    {{a DECODE} {10870 ns} 0} \
    {{handshake datos} {11410 ns} 0} \
    {{fin lw IMG_SIZE} {11450 ns} 0}

# El script base crea mas cursores de los que usa esta figura
for {set i 6} {$i > 5} {incr i -1} {
    catch {wave cursor delete $i}
}
configure wave -signalnamewidth 1
update
WaveRestoreZoom {10790 ns} {11470 ns}
