#!/usr/bin/env bash
#==========================================================================
# run_compliance.sh -- compile & run the official riscv-tests rv32ui suite
#                      on the rv_core (Icarus Verilog).
#
# Uses the UNMODIFIED upstream test bodies (rv32ui/*.S -> rv64ui/*.S) and
# test_macros.h, with our own minimal bare-metal env (env/riscv_test.h +
# env/link.ld) that signals pass/fail via a memory-mapped tohost store.
#
# Requirements: riscv64-unknown-elf-gcc, iverilog/vvp, python3.
#
# Usage:  ./run_compliance.sh           # run the applicable RV32I tests
#         ./run_compliance.sh all       # attempt every rv32ui file
#==========================================================================
set -u
cd "$(dirname "$0")"

CC=riscv64-unknown-elf-gcc
OC=riscv64-unknown-elf-objcopy
INC="-I env -I macros -I rv64ui"
CFLAGS="-march=rv32i -mabi=ilp32 -nostdlib -nostartfiles -ffreestanding -O0 -g"
LDFLAGS="-Wl,-T,env/link.ld"

RTL="../rtl/riscv/rv_alu.v ../rtl/riscv/rv_regfile.v ../rtl/riscv/rv_imm_gen.v \
     ../rtl/riscv/rv_control.v ../rtl/riscv/rv_hazard.v ../rtl/riscv/rv_core.v \
     ../rtl/riscv/rv_mem.v ../rtl/riscv/rv_soc.v"

mkdir -p work

# Applicable RV32I base tests. Excluded by design (need features outside RV32I):
#   fence_i  -> requires Zifencei (self-modifying code / instruction fence)
#   ma_data  -> requires misaligned-access trap handling (privileged env)
# Pass "all" to attempt these too (they are expected to be N/A).
TESTS_BASE="simple add addi and andi auipc beq bge bgeu blt bltu bne \
            jal jalr lb lbu lh lhu lui lw or ori sb sh sw sll slli \
            slt slti sltiu sltu sra srai srl srli sub xor xori \
            ld_st st_ld"
TESTS_EXTRA="fence_i ma_data"

if [ "${1:-}" = "all" ]; then
    TESTS="$TESTS_BASE $TESTS_EXTRA"
else
    TESTS="$TESTS_BASE"
fi

# Build the simulation snapshot once.
echo "Compiling RTL + compliance testbench..."
iverilog -g2012 -I ../rtl/riscv -o work/tb_comp.out $RTL tb_compliance.v 2>work/iverilog.log
if [ $? -ne 0 ]; then echo "RTL compile FAILED:"; cat work/iverilog.log; exit 1; fi

pass=0; fail=0; na=0
echo "=================================================================="
printf "%-10s %s\n" "TEST" "RESULT"
echo "------------------------------------------------------------------"
for t in $TESTS; do
    src="rv32ui/$t.S"
    if [ ! -f "$src" ]; then printf "%-10s %s\n" "$t" "MISSING-SRC"; na=$((na+1)); continue; fi

    # compile
    if ! $CC $CFLAGS $INC $LDFLAGS -o "work/$t.elf" "$src" 2>"work/$t.cc.log"; then
        printf "%-10s %s\n" "$t" "BUILD-N/A (see work/$t.cc.log)"; na=$((na+1)); continue
    fi
    $OC -O binary "work/$t.elf" "work/$t.bin"
    python3 - "work/$t.bin" "work/$t.hex" <<'PY'
import struct,sys
d=open(sys.argv[1],'rb').read()
if len(d)%4: d+=b'\x00'*(4-len(d)%4)
w=struct.unpack('<%dI'%(len(d)//4),d)
open(sys.argv[2],'w').write('\n'.join('%08x'%x for x in w)+'\n')
PY

    # run
    out=$(vvp work/tb_comp.out +HEX="work/$t.hex" +NAME="$t" 2>/dev/null \
          | grep -E "\*\*\*")
    echo "$out"
    if echo "$out" | grep -q "PASS"; then pass=$((pass+1));
    else fail=$((fail+1)); fi
done
echo "------------------------------------------------------------------"
echo "PASS=$pass  FAIL=$fail  N/A=$na"
echo "=================================================================="
[ "$fail" -eq 0 ] && echo "ALL APPLICABLE RV32I TESTS PASSED" || echo "SOME TESTS FAILED"
exit $fail
