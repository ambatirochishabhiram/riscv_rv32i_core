// riscv_test.h -- minimal BARE-METAL test environment for the rv_core.
//
// The official riscv-tests "p" environment assumes a privileged/trap-capable
// core (mtvec, CSRs, mret). This minimal RV32I core implements only the base
// integer ISA, so we provide our own non-privileged environment that:
//   * places the reset vector (_start) at address 0x0 (the core's RESET_PC),
//   * runs the UNMODIFIED official test body,
//   * signals completion by writing a "tohost" word at a fixed address:
//         tohost == 1            -> ALL TESTS PASSED
//         tohost == (n<<1)|1     -> FAILED at test number n
//
// The bundled compliance testbench watches the data-memory bus for the write
// to TOHOST_ADDR and reports PASS/FAIL. This is the standard technique used to
// run riscv-tests on cores without trap support.
//
// The test *bodies* (isa/rv32ui/*.S -> isa/rv64ui/*.S) and test_macros.h are
// the official, unmodified upstream sources (see LICENSE.riscv-tests).

#ifndef _ENV_RV_CORE_H
#define _ENV_RV_CORE_H

//----------------------------------------------------------------------
// Test-number register (matches upstream: TESTNUM is gp/x3)
//----------------------------------------------------------------------
#define TESTNUM gp

// Markers the test bodies reference (content irrelevant for a base-I core)
#define RVTEST_RV32U
#define RVTEST_RV64U
#define RVTEST_RV32M
#define RVTEST_RV64M

// Fixed memory-mapped completion address (must match the testbench & linker)
#define TOHOST_ADDR 0x2000

//----------------------------------------------------------------------
// Code section framing
//----------------------------------------------------------------------
#define RVTEST_CODE_BEGIN                                               \
        .section .text.init;                                            \
        .align 6;                                                       \
        .globl _start;                                                  \
_start:

#define RVTEST_CODE_END

//----------------------------------------------------------------------
// Pass / fail: write the result word to the fixed tohost address, then spin.
//   gp (TESTNUM) holds the current test number on failure.
//----------------------------------------------------------------------
#define RVTEST_PASS                                                     \
        fence;                                                          \
        li   TESTNUM, 1;                                                \
        li   t0, TOHOST_ADDR;                                           \
        sw   TESTNUM, 0(t0);                                            \
1:      j 1b;

#define RVTEST_FAIL                                                     \
        fence;                                                          \
        slli TESTNUM, TESTNUM, 1;                                       \
        ori  TESTNUM, TESTNUM, 1;                                       \
        li   t0, TOHOST_ADDR;                                           \
        sw   TESTNUM, 0(t0);                                            \
1:      j 1b;

//----------------------------------------------------------------------
// Data section framing
//----------------------------------------------------------------------
#define RVTEST_DATA_BEGIN  .align 4;
#define RVTEST_DATA_END

#endif // _ENV_RV_CORE_H
