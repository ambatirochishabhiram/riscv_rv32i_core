/* link.ld -- bare-metal layout for rv_core compliance tests.
 *
 * The core resets to PC = 0x0, so .text.init (containing _start) is placed
 * first. All code+data live in a single flat region that maps onto the
 * unified rv_mem array (word-addressable). The tohost address (0x2000) sits
 * inside this region and is watched by the testbench.
 *
 * Total image must fit within the testbench memory (WORDS*4 bytes).
 */
OUTPUT_ARCH("riscv")
ENTRY(_start)

MEMORY
{
  RAM (rwx) : ORIGIN = 0x00000000, LENGTH = 0x8000   /* 32 KiB */
}

SECTIONS
{
  . = 0x00000000;

  .text.init : { *(.text.init) } > RAM
  .text      : { *(.text) *(.text.*) } > RAM

  . = ALIGN(4);
  .rodata    : { *(.rodata) *(.rodata.*) *(.srodata*) } > RAM
  .data      : { *(.data) *(.data.*) *(.sdata*) } > RAM
  .bss       : { *(.bss) *(.bss.*) *(.sbss*) *(COMMON) } > RAM

  _end = .;
}
