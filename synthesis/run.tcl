set_db init_lib_search_path /home/l210/EC25M2007_Digital_Project/PROJECT/req/LIB

set_db init_hdl_search_path ../rtl/

read_libs slow_vdd1v0_basicCells.lib

read_physical -lefs {/home/l210/EC25M2007_Digital_Project/PROJECT/req/LEF/gsclib045_tech.lef /home/l210/EC25M2007_Digital_Project/PROJECT/req/LEF/gsclib045_macro.lef}


set_dont_use [get_lib_cells */SDFF*]


read_hdl project.v
elaborate
read_sdc /home/l210/EC25M2007_Digital_Project/PROJECT/req/constraints/constraints_pos.sdc

set_db syn_generic_effort medium
set_db syn_map_effort medium
set_db syn_opt_effort medium



syn_generic
syn_map
syn_opt

#reports
report_timing > reports/report_timing.rpt
report_power  > reports/report_power.rpt
report_area   > reports/report_area.rpt
report_qor    > reports/report_qor.rpt
report_sequential -deleted  > reports/report_dft.rpt



#Outputs
write_hdl > outputs/pro_netlist.v
write_sdc > outputs/pro_sdc.sdc
write_sdf -timescale ns -nonegchecks -recrem split -edges check_edge  -setuphold split > outputs/delays.sdf
