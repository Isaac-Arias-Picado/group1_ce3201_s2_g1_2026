# Primera instruccion y primer sw del testbench del docente.
# Uso (desde sprint4/tests/sv): vsim -view rv32i_prof.wlf -do wave_marcas_instruccion.do
do wave_rv32i_cpu.do

WaveRestoreCursors \
    {{fin reset} {25 ns} 0} \
    {{handshake fetch} {60 ns} 0} \
    {{a DECODE} {65 ns} 0} \
    {{PC avanza} {95 ns} 0} \
    {{espera escritura} {265 ns} 0} \
    {{ready datos} {290 ns} 0}

# El script base crea mas cursores de los que usa esta figura
for {set i 6} {$i > 6} {incr i -1} {
    catch {wave cursor delete $i}
}
configure wave -signalnamewidth 1
update
WaveRestoreZoom {0 ns} {300 ns}
