#!/usr/bin/env python3
"""
gen_prog_vh.py -- turn a $readmemh-style hex image into a Verilog include
that deposits the words directly into the testbench memory array.

Usage: python3 gen_prog_vh.py in.hex out.vh

The generated file is meant to be `included inside the load_program task of
tb_rv_core.v, so the program needs no external file at simulation time and
runs identically in Vivado xsim, Icarus, ModelSim, etc.
"""
import sys

def main():
    src, dst = sys.argv[1], sys.argv[2]
    words = [l.strip() for l in open(src) if l.strip()]
    with open(dst, "w") as f:
        f.write("// AUTO-GENERATED from tb/cpu_test.s by tb/asm.py + gen_prog_vh.py\n")
        f.write("// Do not edit by hand. Deposits the CPU self-test program into\n")
        f.write("// the SoC memory array (included inside task load_program).\n")
        for i, w in enumerate(words):
            f.write("    dut.u_mem.mem[%d] = 32'h%s;\n" % (i, w))
    sys.stderr.write("generated %s with %d words\n" % (dst, len(words)))

if __name__ == "__main__":
    main()
