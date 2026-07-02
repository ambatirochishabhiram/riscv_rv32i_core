#==========================================================================
# report_rv_core.tcl -- create project, SYNTH + IMPLEMENT (place & route),
#                       and dump EXACT post-route timing + utilization for
#                       the 5-stage RV32I core (rv_soc = core + memory).
#
# USAGE (recommended, batch):
#   vivado -mode batch -source report_rv_core.tcl
# USAGE (GUI Tcl console):
#   source <path>/report_rv_core.tcl
#
# Outputs (written next to this script, in reports/out_rv_core/):
#   rv_core_utilization_impl.rpt   - exact LUT/FF/DSP/BRAM after place&route
#   rv_core_timing_summary_impl.rpt- full timing summary (WNS/TNS/etc.)
#   rv_core_worst_paths.rpt        - top-10 worst setup paths (critical path)
#   rv_core_fmax.txt               - clock period, WNS, and COMPUTED Fmax
#==========================================================================

# ---- resolve paths from this script's location (reports/ -> repo root) ----
set script_dir [file normalize [file dirname [info script]]]
set root       [file normalize "$script_dir/.."]
set outdir     "$script_dir/out_rv_core"
file mkdir $outdir

set part xc7a200tfbg676-2
set proj_dir "$script_dir/proj_rv_core"
create_project rv_core_rpt $proj_dir -part $part -force

# ---- RTL ----
# NOTE: top is rv_core (the CPU itself), NOT rv_soc. rv_soc includes rv_mem,
# a 16 KiB distributed-RAM model that blows up to 1024 RAM128X1D primitives
# (~6000 LUTs) and makes P&R take ~1 hour + ~5 GB RAM (it can crash Vivado
# with "Spawn failed"). For honest CPU area/Fmax we report rv_core alone
# (~1400 LUTs). On a real SoC, main memory would be BRAM, not LUTRAM.
add_files -norecurse [list \
    "$root/rtl/riscv/rv32i_defs.vh" \
    "$root/rtl/riscv/rv_alu.v" \
    "$root/rtl/riscv/rv_regfile.v" \
    "$root/rtl/riscv/rv_imm_gen.v" \
    "$root/rtl/riscv/rv_control.v" \
    "$root/rtl/riscv/rv_hazard.v" \
    "$root/rtl/riscv/rv_core.v" ]
set_property file_type {Verilog Header} [get_files "$root/rtl/riscv/rv32i_defs.vh"]
set_property include_dirs [list "$root/rtl/riscv"] [get_filesets sources_1]

# ---- constraints ----
add_files -fileset constrs_1 -norecurse "$root/constraints/rv_core.xdc"

# ---- top ----
set_property top rv_core [get_filesets sources_1]
update_compile_order -fileset sources_1

# ---- synthesis ----
launch_runs synth_1 -jobs 4
wait_on_run synth_1

# ---- implementation (place & route) ----
launch_runs impl_1 -jobs 4
wait_on_run impl_1

# ---- open the implemented design and write reports ----
open_run impl_1

report_utilization     -file "$outdir/rv_core_utilization_impl.rpt"
report_timing_summary  -file "$outdir/rv_core_timing_summary_impl.rpt"
# ---- INTERNAL (register-to-register) worst paths -- the meaningful metric
#      for soft IP (chip I/O is intentionally relaxed in the XDC).
report_timing -from [all_registers] -to [all_registers] \
              -max_paths 10 -nworst 10 -delay_type max -sort_by slack \
              -file "$outdir/rv_core_internal_paths.rpt"

report_timing -max_paths 10 -nworst 10 -delay_type max -sort_by slack \
              -file "$outdir/rv_core_worst_paths.rpt"

# ---- compute exact Fmax from WNS on clock 'clk' ----
set period [get_property PERIOD [get_clocks clk]]
set wns [get_property SLACK [get_timing_paths -from [all_registers] -to [all_registers] -max_paths 1 -nworst 1 -setup]]
set achieved [expr {$period - $wns}]
set fmax [expr {1000.0 / $achieved}]   ;# period in ns -> MHz
set fh [open "$outdir/rv_core_fmax.txt" w]
puts $fh "================ rv_core (RV32I CPU) ================"
puts $fh "Device           : $part"
puts $fh "Constrained clk  : $period ns  ([format %.2f [expr {1000.0/$period}]] MHz target)"
puts $fh "WNS (setup slack): $wns ns"
puts $fh "Achieved period  : [format %.3f $achieved] ns"
puts $fh "EXACT Fmax (internal reg->reg): [format %.2f $fmax] MHz"
    puts $fh "Note: chip I/O paths are relaxed in the XDC (unpinned soft IP);"
    puts $fh "      this Fmax is the true internal logic limit."
puts $fh "===================================================="
puts $fh "(Fmax = 1 / (constrained_period - WNS).  Positive WNS => met,"
puts $fh " and the real max frequency is higher than the target.)"
close $fh

puts "##############################################################"
puts "# rv_core: EXACT Fmax = [format %.2f $fmax] MHz  (WNS=$wns ns, period=$period ns)"
puts "# reports written to: $outdir"
puts "##############################################################"
