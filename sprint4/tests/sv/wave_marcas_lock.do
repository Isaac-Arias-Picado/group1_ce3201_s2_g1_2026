# Arbitraje entre el host y el CPU: lock de la transaccion.
# Uso (desde sprint4/tests/sv): vsim -view system_top.wlf -do wave_marcas_lock.do
do wave_system_top.do

WaveRestoreCursors \
    {{start} {10830 ns} 0} \
    {{grant fetch} {10840 ns} 0} \
    {{lock} {10850 ns} 0} \
    {{host espera} {10860 ns} 0} \
    {{fin fetch} {10870 ns} 0}

# El script base crea mas cursores de los que usa esta figura
for {set i 6} {$i > 5} {incr i -1} {
    catch {wave cursor delete $i}
}
configure wave -signalnamewidth 1
update
WaveRestoreZoom {10655 ns} {10890 ns}
