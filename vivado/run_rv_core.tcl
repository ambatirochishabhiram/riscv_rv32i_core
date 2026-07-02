#==========================================================================
# run_rv_core.tcl -- one-shot Vivado script: create project, simulate,
#                    and synthesize the 5-stage RV32I core.
#
# USAGE (batch):  vivado -mode batch -source run_rv_core.tcl
# USAGE (GUI):    open Vivado, then  source run_rv_core.tcl
#
# Run this from the repository root (the folder that contains rtl/, tb/, ...)
# so the relative paths resolve. The script derives all paths from its own
# location, so it also works if sourced from elsewhere.
#==========================================================================

# Resolve repo root from this script's location (vivado/..)
set script_dir [file normalize [file dirname [info script]]]
set root       [file normalize "$script_dir/.."]

set proj_name 5s_rV
set proj_dir  "$root/vivado/proj_rv_core"
set part      xc7a200tfbg676-2

file mkdir $proj_dir
create_project $proj_name $proj_dir -part $part -force

# ---- RTL sources ----
add_files -norecurse [list \
    "$root/rtl/riscv/rv32i_defs.vh" \
    "$root/rtl/riscv/rv_alu.v" \
    "$root/rtl/riscv/rv_regfile.v" \
    "$root/rtl/riscv/rv_imm_gen.v" \
    "$root/rtl/riscv/rv_control.v" \
    "$root/rtl/riscv/rv_hazard.v" \
    "$root/rtl/riscv/rv_core.v" \
    "$root/rtl/riscv/rv_mem.v" \
    "$root/rtl/riscv/rv_soc.v" ]

# rv32i_defs.vh is an include file
set_property file_type {Verilog Header} [get_files "$root/rtl/riscv/rv32i_defs.vh"]

# ---- Constraints ----
add_files -fileset constrs_1 -norecurse "$root/constraints/rv_core.xdc"

# ---- Simulation sources (testbench + embedded program include) ----
add_files -fileset sim_1 -norecurse [list \
    "$root/tb/tb_rv_core.v" \
    "$root/tb/cpu_test_prog.vh" ]
set_property file_type {Verilog Header} [get_files "$root/tb/cpu_test_prog.vh"]

# Make the tb/ folder an include dir so `include "cpu_test_prog.vh" resolves
set_property include_dirs [list "$root/rtl/riscv" "$root/tb"] [get_filesets sources_1]
set_property include_dirs [list "$root/rtl/riscv" "$root/tb"] [get_filesets sim_1]

set_property top rv_soc      [get_filesets sources_1]
set_property top tb_rv_core  [get_filesets sim_1]
update_compile_order -fileset sources_1
update_compile_order -fileset sim_1

# ---- Behavioral simulation ----
set_property -name {xsim.simulate.runtime} -value {2000ns} -objects [get_filesets sim_1]
launch_simulation
run all
puts "==== behavioral simulation finished (see transcript above for PASS/FAIL) ===="

# ---- Synthesis + utilization/timing reports ----
launch_runs synth_1 -jobs 4
wait_on_run synth_1
open_run synth_1 -name synth_1
report_utilization -file "$proj_dir/rv_core_utilization.rpt"
report_timing_summary -file "$proj_dir/rv_core_timing.rpt"
puts "==== synthesis finished. Reports in $proj_dir ===="
puts "     rv_core_utilization.rpt  (area)"
puts "     rv_core_timing.rpt       (Fmax / WNS @ 100 MHz)"
