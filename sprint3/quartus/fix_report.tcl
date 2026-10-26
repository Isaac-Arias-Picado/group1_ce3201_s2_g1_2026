# fix_report.tcl
# Script que corre automáticamente al finalizar la compilación en Quartus.

set project_name "vjtag_demo_top"
set output_dir "../output_files"

set source_file [file join $output_dir "$project_name.flow.rpt"]
set dest_file [file join $output_dir "${project_name}_flow.rpt"]

if {[file exists $source_file]} {
    file copy -force $source_file $dest_file
    post_message "Reporte copiado a $dest_file para el Gatekeeper."
} else {
    post_message -type warning "No se encontró $source_file. No se pudo copiar."
}