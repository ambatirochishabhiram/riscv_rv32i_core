#==========================================================================
# rv_core.xdc -- Xilinx 7-series constraints for the 5-stage RV32I core
#
# Target device : xc7a200tfbg676-2 (Artix-7)
# Clock target  : 100 MHz (10 ns).  Measured (post-route) on this device:
#                 WNS +0.6 ns -> ~106 MHz internal. The worst path is the EX
#                 stage: idex_rs1 -> ALU(add/sub via CARRY4)+branch -> exmem_alu.
#
# This is soft IP (no fixed board pinout). Internal register-to-register
# timing is the meaningful metric; chip-I/O paths are relaxed so the timing
# report reflects the true internal critical path. Replace the I/O section
# with real set_input/output_delay when you wire it to actual pins.
#==========================================================================

# ---- Primary clock: 100 MHz ----
create_clock -name clk -period 10.000 -waveform {0.000 5.000} [get_ports clk]

# Async, active-low reset -> not timed
set_false_path -from [get_ports rst_n]

# ---- Relax chip I/O (unpinned soft IP): internal reg->reg still fully timed ----
set_false_path -to   [all_outputs]
set_input_delay -clock clk 0.000 [all_inputs]
set_false_path -from [get_ports rst_n]
