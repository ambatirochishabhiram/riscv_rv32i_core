# RV32I CPU self-test program
# Exercises arithmetic, logical, shifts, immediates, loads/stores,
# branches, jumps, forwarding paths, and load-use hazards.
# On success writes 0x600D_C0DE to x31 (and to mem[0x100]).
# On any failure writes the failing checkpoint id to x31 and halts.

        li   x1, 10
        li   x2, 20
        add  x3, x1, x2          # 30 ; also exercises forwarding x1,x2->EX
        li   x4, 30
        bne  x3, x4, fail1       # check add

        sub  x5, x2, x1          # 10
        li   x6, 10
        bne  x5, x6, fail2

        # immediate ops
        addi x7, x0, -5          # -5
        li   x8, -5
        bne  x7, x8, fail3

        # logical
        li   x9,  0x0F0
        li   x10, 0x0FF
        and  x11, x9, x10        # 0x0F0
        li   x12, 0x0F0
        bne  x11, x12, fail4
        or   x13, x9, x10        # 0x0FF
        bne  x13, x10, fail5
        xor  x14, x9, x10        # 0x00F
        li   x15, 0x00F
        bne  x14, x15, fail6

        # shifts
        li   x16, 1
        slli x17, x16, 4         # 16
        li   x18, 16
        bne  x17, x18, fail7
        srli x19, x18, 2         # 4
        li   x20, 4
        bne  x19, x20, fail8
        li   x21, -16
        srai x22, x21, 2         # -4
        li   x23, -4
        bne  x22, x23, fail9

        # SLT / SLTU
        li   x24, -1
        li   x25, 1
        slt  x26, x24, x25       # 1 (signed -1 < 1)
        li   x27, 1
        bne  x26, x27, fail10
        sltu x28, x24, x25       # 0 (unsigned 0xffffffff < 1 ? no)
        bne  x28, x0, fail11

        # load-use hazard: store then load, then immediately use
        li   x1, 0x123
        li   x2, 0x40            # address 64
        sw   x1, 0(x2)
        lw   x3, 0(x2)           # load
        addi x4, x3, 1           # load-use: needs stall
        li   x5, 0x124
        bne  x4, x5, fail12

        # byte / half access
        li   x1, 0xAABBCCDD
        li   x2, 0x80            # address 128
        sw   x1, 0(x2)
        lbu  x3, 0(x2)           # 0xDD
        li   x4, 0xDD
        bne  x3, x4, fail13
        lb   x5, 3(x2)           # 0xAA sign-extended -> 0xFFFFFFAA
        li   x6, 0xFFFFFFAA
        bne  x5, x6, fail14
        lhu  x7, 2(x2)           # 0xAABB
        li   x8, 0xAABB
        bne  x7, x8, fail15

        # branch taken/not-taken + forwarding across branch
        li   x9, 5
        li   x10, 5
        beq  x9, x10, btarget
        j    fail16
btarget:
        li   x11, 7
        blt  x10, x11, btarget2  # 5 < 7 taken
        j    fail17
btarget2:

        # jal / jalr (function call)
        li   x12, 100
        jal  x1, addfive         # ra=return
        li   x13, 105
        bne  x12, x13, fail18

        # loop: sum 1..10 = 55
        li   x14, 0              # sum
        li   x15, 1              # i
        li   x16, 11
loop:
        bge  x15, x16, loopend
        add  x14, x14, x15
        addi x15, x15, 1
        j    loop
loopend:
        li   x17, 55
        bne  x14, x17, fail19

        # success
        li   x31, 0x600DC0DE
        li   x2, 0x100
        sw   x31, 0(x2)
done:
        j    done

# subroutine: x12 += 5 ; return via ra(x1)
addfive:
        addi x12, x12, 5
        jalr x0, 0(x1)

fail1:  li x31, 1
        j halt
fail2:  li x31, 2
        j halt
fail3:  li x31, 3
        j halt
fail4:  li x31, 4
        j halt
fail5:  li x31, 5
        j halt
fail6:  li x31, 6
        j halt
fail7:  li x31, 7
        j halt
fail8:  li x31, 8
        j halt
fail9:  li x31, 9
        j halt
fail10: li x31, 10
        j halt
fail11: li x31, 11
        j halt
fail12: li x31, 12
        j halt
fail13: li x31, 13
        j halt
fail14: li x31, 14
        j halt
fail15: li x31, 15
        j halt
fail16: li x31, 16
        j halt
fail17: li x31, 17
        j halt
fail18: li x31, 18
        j halt
fail19: li x31, 19
        j halt
halt:
        j halt
