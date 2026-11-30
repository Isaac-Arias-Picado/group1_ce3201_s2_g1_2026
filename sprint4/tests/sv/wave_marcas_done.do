# Fin de la ejecucion 1: escritura de STATUS, done y busy.
# Uso (desde sprint4/tests/sv): vsim -view system_top.wlf -do wave_marcas_done.do
do wave_system_top.do

WaveRestoreCursors \
    {{sw STATUS} {675330 ns} 0} \
    {{host toma el bus} {675340 ns} 0} \
    {{ready STATUS} {675360 ns} 0} \
    {{sube done} {675370 ns} 0} \
    {{baja busy} {675390 ns} 0}

# El script base crea mas cursores de los que usa esta figura
for {set i 6} {$i > 5} {incr i -1} {
    catch {wave cursor delete $i}
}
configure wave -signalnamewidth 1
update
WaveRestoreZoom {675270 ns} {675430 ns}
