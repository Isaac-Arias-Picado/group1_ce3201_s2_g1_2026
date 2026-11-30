# Ejecucion 2: stalls sobre una lectura y una escritura del histograma.
# Uso (desde sprint4/tests/sv): vsim -view system_top.wlf -do wave_marcas_stall.do
do wave_system_top.do

WaveRestoreCursors \
    {{stall en lectura} {852050 ns} 0} \
    {{ready lectura} {852110 ns} 0} \
    {{espera escritura} {852330 ns} 0} \
    {{ready escritura} {852370 ns} 0}

# El script base crea mas cursores de los que usa esta figura
for {set i 6} {$i > 4} {incr i -1} {
    catch {wave cursor delete $i}
}
configure wave -signalnamewidth 1
update
WaveRestoreZoom {852000 ns} {852420 ns}
