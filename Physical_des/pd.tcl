# 1. MMMC (timing first)
read_mmmc design.view

# 2. READ ALL LEFs TOGETHER (THIS IS CRITICAL)
read_physical -lef {
    /home/l210/EC25M2007_Digital_Project/PROJECT/req/LEF/gsclib045_tech.lef
   /home/l210/EC25M2007_Digital_Project/PROJECT/req/LEF/gsclib045_macro.lef
}

# 3. Netlist
read_netlist pro_netlist.v

# 4. Power / Ground
set_db init_power_nets  VDD
set_db init_ground_nets VSS

# 5. Initialize design
init_design

# --- Floorplan creation ---
create_floorplan -core_density_size 1.0 0.7 2.5 2.5 2.5 2.5 -core_margins_by die

# --- Read IO pin assignments ---
write_io_file -template pins.io

# --- Read IO pin assignments ---
read_io_file pins.io

# --- Pause for GUI inspection ---
puts "Please adjust the floorplan in GUI now. Press Enter to continue..."
gets stdin

# ------------------------------
# Power Ring (VDD/VSS) setup
# ------------------------------

set_db add_rings_target default          ;# Set the default target for rings
set_db add_rings_extend_over_row 0       ;# Do not extend rings over standard cell rows
set_db add_rings_ignore_rows 0          ;# Do not ignore rows when placing rings
set_db add_rings_avoid_short 0          ;# Do not automatically avoid shorts
set_db add_rings_skip_shared_inner_ring none ;# Do not skip shared inner rings
set_db add_rings_stacked_via_top_layer Metal11    ;# Top via layer for stacked vias
set_db add_rings_stacked_via_bottom_layer Metal1  ;# Bottom via layer for stacked vias
set_db add_rings_via_using_exact_crossover_size 1 ;# Use exact crossover via sizing
set_db add_rings_orthogonal_only true   ;# Only allow orthogonal (horizontal/vertical) wires
set_db add_rings_skip_via_on_pin {standardcell} ;# Skip vias on standard cell pins
set_db add_rings_skip_via_on_wire_shape {noshape} ;# Skip vias on wires without shape

# ------------------------------
# Add core rings
# ------------------------------

add_rings -nets {VDD VSS} \
          -type core_rings \
          -follow core \
          -layer {top Metal11 bottom Metal11 left Metal10 right Metal10} \
          -width {top 0.7 bottom 0.7 left 0.7 right 0.7} \
          -spacing {top 0.2 bottom 0.2 left 0.2 right 0.2} \
          -offset {top 0.5 bottom 0.5 left 0.5 right 0.5} \
          -center 0 \
          -threshold 0 \
          -jog_distance 0 \
          -snap_wire_center_to_grid none


# ------------------------------
# Power Stripe configuration
# ------------------------------

set_db add_stripes_ignore_block_check false          ;# Consider block boundaries while adding stripes
set_db add_stripes_break_at none                     ;# Do not break stripes at specific locations
set_db add_stripes_route_over_rows_only false       ;# Allow stripes over rows, not limited to routing
set_db add_stripes_rows_without_stripes_only false  ;# Allow stripes even where rows already have stripes
set_db add_stripes_extend_to_closest_target none    ;# Do not auto-extend to nearest target
set_db add_stripes_stop_at_last_wire_for_area false ;# Do not stop at last wire
set_db add_stripes_partial_set_through_domain false ;# Only place full-length stripes across domain
set_db add_stripes_ignore_non_default_domains false ;# Include non-default power domains
set_db add_stripes_trim_antenna_back_to_shape none  ;# Do not trim antenna structures
set_db add_stripes_spacing_type edge_to_edge        ;# Measure spacing edge-to-edge
set_db add_stripes_spacing_from_block 0             ;# No extra spacing from block boundaries
set_db add_stripes_stripe_min_length stripe_width   ;# Minimum stripe length = stripe width
set_db add_stripes_stacked_via_top_layer Metal11    ;# Top via layer for stacked vias
set_db add_stripes_stacked_via_bottom_layer Metal1  ;# Bottom via layer for stacked vias
set_db add_stripes_via_using_exact_crossover_size false ;# Use default via sizing
set_db add_stripes_split_vias false                 ;# Do not split vias
set_db add_stripes_orthogonal_only true             ;# Only orthogonal stripes
set_db add_stripes_allow_jog {padcore_ring block_ring} ;# Allow jogs around pad/core rings
set_db add_stripes_skip_via_on_pin {standardcell}   ;# Skip vias on standard cell pins
set_db add_stripes_skip_via_on_wire_shape {noshape} ;# Skip vias on wires without shape

# ------------------------------
# Add power stripes
# ------------------------------

add_stripes -nets {VDD VSS} \
            -layer Metal10 \
            -direction vertical \
            -width 0.3 \
            -spacing 0.4 \
            -set_to_set_distance 5 \
            -start_from left \
            -start_offset 1 \
            -stop_offset 0 \
            -switch_layer_over_obs false \
            -max_same_layer_jog_length 2 \
            -pad_core_ring_top_layer_limit Metal11 \
            -pad_core_ring_bottom_layer_limit Metal1 \
            -block_ring_top_layer_limit Metal11 \
            -block_ring_bottom_layer_limit Metal1 \
            -use_wire_group 0 \
            -snap_wire_center_to_grid none 

# ------------------------------
# Save the floorplan
# ------------------------------

write_floorplan design.fp         ;# Save the current floorplan to file

# Associate global VDD and VSS nets to all standard cell pins for power/ground routing

connect_global_net VDD \
                   -type pg_pin \
                   -pin VDD \
                   -inst_base_name *

connect_global_net VSS \
                   -type pg_pin \
                   -pin VSS \
                   -inst_base_name *


# ------------------------------
# Special Route: connect power rails to standard cell pins
# ------------------------------
set_db route_special_via_connect_to_shape { stripe }     ;# Make vias where the route hits stripes

# Special Route: Connect power rails (VDD/VSS) to core pins via stripes and vias
route_special \
    -connect core_pin \
    -layer_change_range { Metal1(1) Metal11(11) } \
    -block_pin_target nearest_target \
    -core_pin_target first_after_row_end \
    -allow_jogging 1 \
    -crossover_via_layer_range { Metal1(1) Metal11(11) } \
    -nets { VDD VSS } \
    -allow_layer_change 1 \
    -target_via_layer_range { Metal1(1) Metal11(11) }

# Run placement optimization
place_opt_design

# Pause for review before saving
puts "Placement complete. Review Physical View and press Enter to continue..."
gets stdin

# Save post-placement design
write_db placeOpt

# ------------------------------
# Clock Tree Synthesis
# ------------------------------

#generate CTS spec from .sdc
create_clock_tree_spec     

# build the clock tree
clock_opt_design         

#Hold-Violation Optimization 
opt_design -post_cts -hold 

# save design after CTS
write_db postCTSopt         

# ------------------------------
# NanoRoute: Timing & SI-driven routing
# ------------------------------

# set NanoRoute legacy mode (quiet)
eval_legacy { setNanoRouteMode -quiet -timingEngine {} }

# enable timing-driven routing
set_db route_design_with_timing_driven 1

# enable signal integrity driven routing
set_db route_design_with_si_driven 1

# set routing layer range from bottom to top
set_db route_design_bottom_routing_layer 1
set_db route_design_top_routing_layer 11

# perform final detail iteration
set_db route_design_detail_end_iteration 1

# run routing (global + detailed)
route_design -global_detail

# ------------------------------
# RC Extraction and Timing Analysis
# ------------------------------

# Clear any previous parasitics
reset_parasitics

# Extract RC parasitics for routed design
extract_rc

# Save parasitics to SPEF file
write_parasitics -spef_file design.spef -rc_corner rccorners

# Set timing analysis type to OCV (On-Chip Variation)
set_db timing_analysis_type ocv

# Run setup timing analysis after routing
time_design -post_route

# Run hold timing analysis after routing
time_design -post_route -hold

# ------------------------------
# Physical Verification: Run DRC (Design Rule Check)
# ------------------------------

# No DRC rules disabled
set_db check_drc_disable_rules {}                       

# Use automatic NDR spacing
set_db check_drc_ndr_spacing auto                       

# Check default layers only
set_db check_drc_check_only default                     

# Do not check inside via definitions
set_db check_drc_inside_via_def false                   

# Include power/ground nets in DRC
set_db check_drc_exclude_pg_net false                   

# Do not ignore trial routes
set_db check_drc_ignore_trial_route false              

# Include cell blockage in DRC check
set_db check_drc_ignore_cell_blockage false            

# Use min spacing on block obstacles automatically
set_db check_drc_use_min_spacing_on_block_obs auto     

# Specify DRC report file
set_db check_drc_report design.rpt             

# Limit number of violations reported
set_db check_drc_limit 1000                             

# Run the DRC check
check_drc      

delete_routes -regular_wire_with_drc

route_design

check_drc                                         

# Check full chip area
set_db check_drc_area {0 0 0 0}                         

# ------------------------------
# Verify Connectivity
# ------------------------------

# Run connectivity check for all nets, set error and warning limits
check_connectivity -type all -error 1000 -warning 50


#read_power_rail_results -power_db run1/power.db -rail_directory run1/VDD_25C_avg_1


