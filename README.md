# RISC-V RV32I 5-Stage Pipelined CPU

![Verilog](https://img.shields.io/badge/Verilog-2001-blue)
![FPGA](https://img.shields.io/badge/FPGA-Xilinx%20Artix--7%20xc7a200t--2-orange)
![riscv-tests](https://img.shields.io/badge/riscv--tests%20rv32ui-40%2F40%20PASS-brightgreen)
![Synthesis](https://img.shields.io/badge/Synthesis-0%20errors%20%7C%200%20latches-brightgreen)

A synthesizable 32-bit **RISC-V RV32I** processor implementing the classic
**5-stage pipeline** (IF → ID → EX → MEM → WB) in Verilog, with full hazard
handling, verified against the **official RISC-V test suite**.

## Highlights (measured on Xilinx Artix-7 xc7a200t-2, post-route)
- **Fmax 106 MHz** (WNS +0.605 ns); critical path = EX-stage 32-bit ALU
- **~1,418 LUTs, 470 flip-flops, 0 DSP** (register file in distributed RAM)
- **Passes official `riscv-tests` rv32ui: 40/40** applicable instruction tests
- Clean synthesis: **0 errors, 0 inferred latches**

## Architecture
```
 IF → IF/ID → ID → ID/EX → EX → EX/MEM → MEM → MEM/WB → WB
 PC   instr    decode  ALU+branch   data-mem   write-back
      fetch    regfile  forwarding   load/store  to regfile
```
- **Data hazards:** EX/MEM and MEM/WB forwarding into EX operands
- **Load-use hazard:** 1-cycle stall (interlock), then forward
- **Control hazards:** branch resolved in EX with a 2-cycle flush

## Files
| Path | Role |
|------|------|
| `rtl/riscv/rv_alu.v` | combinational ALU |
| `rtl/riscv/rv_regfile.v` | 32×32 register file (x0=0, write-through) |
| `rtl/riscv/rv_imm_gen.v` | immediate generator (I/S/B/U/J) |
| `rtl/riscv/rv_control.v` | instruction decoder |
| `rtl/riscv/rv_hazard.v` | forwarding + load-use stall |
| `rtl/riscv/rv_core.v` | the 5-stage pipeline |
| `rtl/riscv/rv_mem.v`, `rv_soc.v` | memory model + SoC wrapper |
| `tb/` | self-checking testbench + tiny RISC-V assembler |
| `compliance/` | official riscv-tests rv32ui flow |
| `vivado/` | Vivado synth/impl + timing-report scripts |

## Run it
Requires `iverilog`/`vvp` and `python3` (and `riscv64-unknown-elf-gcc` for the
compliance suite).
```bash
make sim          # 19-checkpoint self-test  -> *** PASS *** (x31 = 0x600dc0de)
make compliance   # official riscv-tests     -> PASS=40 FAIL=0
```
In Vivado, for exact device numbers: `source vivado/report_rv_core.tcl`.

## Key achievements
- Built a complete, correct **5-stage pipeline** with full hazard handling
  (forwarding + load-use stall + branch flush) from scratch
- Passed the **official riscv-tests rv32ui suite 40/40** — independent proof of
  ISA correctness, not just a custom demo
- Closed **106 MHz** post-route in **~1,418 LUTs / 470 FF** (<1.1% of the device)
  with **0** synthesis errors and **0** inferred latches
- Pinpointed the exact **critical path** (EX-stage ALU add/sub + branch compare)
  as a concrete optimisation target

## Improvements that can be made
- Add the **M-extension** (multiply/divide) → maps to a DSP48E1
- Add **CSRs + trap/interrupt** support → enables the `rv32mi` machine-mode tests
  (incl. `ma_data`); add **Zifencei** to enable `fence_i`
- Add **branch prediction** to cut the 2-cycle taken-branch penalty
- Replace the idealized memory with **Block RAM** + a ready/valid handshake
- Shorten the EX critical path (split ALU add / move branch compare) to raise Fmax

## Scope (honest)
RV32I base only — no M-extension, CSRs, or traps (`FENCE`/`ECALL`/`CSR` decode
as NOPs). Memory is an idealized model (BRAM on real silicon). Excluded
compliance tests `fence_i` (needs Zifencei) and `ma_data` (needs misaligned-trap
support) are documented, expected.
