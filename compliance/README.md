# RISC-V Compliance: official `riscv-tests` (rv32ui) on `rv_core`

This runs the **official** RISC-V unit tests against the 5-stage core, so you
can make the recognizable claim: *"the core passes the standard riscv-tests
rv32ui suite."*

## Result (reproduced in this repo)

```
PASS = 40   FAIL = 0   N/A = 1 (+1 build-N/A)
ALL APPLICABLE RV32I TESTS PASSED
```

The 40 passing tests cover every RV32I base instruction class:

| Class | Tests |
|-------|-------|
| Arithmetic (reg/imm) | add addi sub |
| Logical | and andi or ori xor xori |
| Shifts | sll slli srl srli sra srai |
| Compare | slt slti sltu sltiu |
| Upper-imm | lui auipc |
| Branches | beq bne blt bge bltu bgeu |
| Jumps | jal jalr |
| Loads | lb lbu lh lhu lw |
| Stores | sb sh sw |
| Load/store hazards | ld_st st_ld |
| Sanity | simple |

### Intentionally excluded (outside RV32I base — honest scoping)

| Test | Why it's N/A |
|------|--------------|
| `fence_i` | Requires the **Zifencei** extension (instruction-fetch fence for self-modifying code). Not part of RV32I base; it won't even assemble for `-march=rv32i`. |
| `ma_data` | Tests **misaligned** load/store **trap** handling, which needs the privileged/trap environment this minimal core deliberately omits. Forcing it reports a fail at sub-test 1, as expected. |

Both are documented, expected exclusions — not defects. Implementing them would
require adding Zifencei and a trap/CSR layer (a natural future extension).

## How it works

The official "p" test environment assumes a trap-capable privileged core
(`mtvec`, CSRs, `mret`). This core implements only base RV32I, so we supply our
own **minimal bare-metal environment**:

- `env/riscv_test.h` — defines `RVTEST_CODE_BEGIN/END` (puts `_start` at the
  core's reset PC = 0x0) and `RVTEST_PASS/FAIL`, which signal completion by
  **storing a word to a fixed "tohost" address (0x2000)**:
  - `tohost == 1` → all sub-tests passed,
  - `tohost == (n<<1)|1` → failed at sub-test `n`.
- `env/link.ld` — flat memory layout matching the unified `rv_mem` (reset
  vector first, image well under the 16 KiB test memory; tohost at word 2048).
- `tb_compliance.v` — loads the program, then **watches the data-memory write
  bus** for the store to 0x2000 and prints PASS/FAIL with the cycle count.

The **test bodies** (`rv32ui/*.S` → `rv64ui/*.S`) and `macros/test_macros.h`
are the **unmodified upstream sources** (see `LICENSE.riscv-tests`). Only the
*environment* (how pass/fail is signaled) is ours — this is the standard way to
run riscv-tests on a core without trap support (the same idea Spike/whisper-free
"tohost" handshake uses, simplified to a single store).

## Run it

Requirements: `riscv64-unknown-elf-gcc`, `iverilog`/`vvp`, `python3`.

```bash
cd compliance
./run_compliance.sh        # the 40 applicable RV32I tests
./run_compliance.sh all    # also attempt fence_i / ma_data (expected N/A)
```

Or from the repo root: `make compliance`.

## Files

```
compliance/
├── README.md
├── run_compliance.sh      # build + run all tests, summarize
├── tb_compliance.v        # tohost-watching testbench
├── env/
│   ├── riscv_test.h       # our minimal bare-metal test env
│   └── link.ld            # linker script (reset @ 0x0)
├── macros/test_macros.h   # OFFICIAL upstream macros (unmodified)
├── rv32ui/*.S             # OFFICIAL upstream RV32 wrappers (unmodified)
├── rv64ui/*.S             # OFFICIAL upstream test bodies (unmodified)
├── LICENSE.riscv-tests    # upstream license for the included sources
└── work/                  # generated ELFs/hex/sim (gitignore-able)
```
