load_package project
set root [file normalize [file join [file dirname [info script]] ..]]
set target [file join $root quartus]
file mkdir $target
cd $target
project_new traffic_core -overwrite
set_global_assignment -name FAMILY "FLEX 10K"
set_global_assignment -name DEVICE EPF10K20TC144-3
set_global_assignment -name TOP_LEVEL_ENTITY traffic_core
set_global_assignment -name VERILOG_FILE ../rtl/traffic_core.v
set_global_assignment -name PROJECT_OUTPUT_DIRECTORY build
export_assignments
project_close
project_new traffic_top -overwrite
set_global_assignment -name FAMILY "FLEX 10K"
set_global_assignment -name DEVICE EPF10K20TC144-3
set_global_assignment -name TOP_LEVEL_ENTITY traffic_top
foreach source {traffic_core.v input_filter.v traffic_top.v} {
    set_global_assignment -name VERILOG_FILE ../rtl/$source
}
set_global_assignment -name PROJECT_OUTPUT_DIRECTORY build_top
export_assignments
project_close
puts "Logic-only project created. No board pin assignments; DO NOT DOWNLOAD."
