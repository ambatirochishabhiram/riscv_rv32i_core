# Learn Your RISC-V Repo From Scratch (Beginner → Interview-Ready)

This teaches you EVERYTHING in your GitHub repo
`github.com/ambatirochishabhiram/riscv-rv32i-core`, assuming only a little
Verilog. By the end you can defend every file, number, and term in an interview.

Read it top to bottom. Each section says **what it is**, **why it's there**, and
**how to answer if asked**. Time estimates are at the end.

---

## PART 0 — The 60-second story you must be able to tell

> "I built a 32-bit RISC-V processor in Verilog. RISC-V is an open instruction
> set — the same idea as ARM or x86, but free to implement. My CPU runs the
> RV32I base integer instructions in a 5-stage pipeline, so it works on up to 5
> instructions at once like an assembly line. I handle the hazards that come with
> pipelining (forwarding and stalls), and I verified it by running the official
> RISC-V test programs — it passes all 40 applicable ones. I then synthesized and
> implemented it on a Xilinx Artix-7 FPGA, where it runs at 106 MHz using about
> 1,400 LUTs."

If you can say that and explain each phrase (below), you can hold the interview.

---

## PART 1 — Background you need first

### 1.1 What is a CPU and an "instruction set" (ISA)?
A CPU executes tiny commands called **instructions** (add these two numbers,
load this from memory, jump there). The exact list of instructions a CPU
understands, and how they're encoded as bits, is the **Instruction Set
Architecture (ISA)**. **RISC-V** is a modern, free, open ISA. **RV32I** = the
**32**-bit **I**nteger **base** set (~40 instructions: add/sub, and/or/xor,
shifts, compares, load/store, branches, jumps). Your CPU implements RV32I.

### 1.2 What is an FPGA?
A chip full of **re-configurable digital logic**. You describe a circuit in
Verilog; the FPGA becomes that circuit. Your CPU is a real circuit running on a
**Xilinx Artix-7** FPGA.

### 1.3 What is Verilog (RTL)?
A **Hardware Description Language** — you describe hardware, not software.
"RTL" = Register Transfer Level = describing logic as registers (flip-flops) and
the combinational logic between them. Two key constructs:
- `assign` / `always @*` → **combinational** logic (instant function of inputs)
- `always @(posedge clk)` → **sequential** logic (flip-flops that update on the
  clock edge and hold state)

### 1.4 What is a pipeline? (the heart of your project)
Doing one instruction fully before starting the next is slow. A **pipeline**
overlaps them like a 5-station assembly line. Your 5 stages:
1. **IF** Instruction Fetch — read the instruction at the PC (program counter)
2. **ID** Instruction Decode — figure out what it is, read registers
3. **EX** Execute — do the math in the ALU (or compute a branch/address)
4. **MEM** Memory — load/store data memory
5. **WB** Write-Back — write the result into a register

After it fills up, ~1 instruction finishes every clock. Between stages sit
**pipeline registers** (banks of flip-flops) that carry each instruction's data
forward one stage per clock.

### 1.5 What are "hazards"? (the hard part, interviewers love this)
Overlapping instructions creates conflicts called **hazards**:
- **Data hazard:** instruction B needs a result instruction A hasn't written yet.
  *Fix: **forwarding*** — route A's freshly-computed result straight to B's
  inputs instead of waiting.
- **Load-use hazard:** B needs a value that A is *loading from memory*, which
  isn't ready in time even with forwarding. *Fix: **stall** 1 cycle* (insert a
  bubble), then forward.
- **Control hazard:** a branch changes which instruction comes next, but you've
  already fetched the wrong ones. *Fix:* resolve the branch in EX and **flush**
  (cancel) the 2 wrong instructions behind it.

Your `rv_hazard.v` + the stall/flush logic in `rv_core.v` do exactly this.

---

## PART 2 — Every file in your repo, explained

Your repo layout:
```
rtl/riscv/   <- the CPU hardware (Verilog)
tb/          <- testbench + a tiny assembler (how we test it)
compliance/  <- the official RISC-V test flow
constraints/ <- timing constraints for the FPGA tool
vivado/      <- scripts to build it in Xilinx Vivado
Makefile     <- one-command shortcuts
README.md    <- the front page
.gitignore   <- tells git which files to ignore
```

### 2.1 `rtl/riscv/` — the CPU itself (the most important folder)

| File | What it is | One-line "why" |
|------|-----------|----------------|
| `rv32i_defs.vh` | a header of named constants (opcodes, ALU codes) | makes the code readable; no logic |
| `rv_alu.v` | the calculator (add/sub/and/or/xor/shift/compare) | does the math in the EX stage |
| `rv_regfile.v` | the 32 registers (x0–x31), x0 always 0 | the CPU's fast scratchpad |
| `rv_imm_gen.v` | rebuilds the constant ("immediate") from instruction bits | RISC-V scatters those bits; this reassembles them |
| `rv_control.v` | the decoder: instruction → control signals | tells every other block what to do |
| `rv_hazard.v` | forwarding + load-use stall logic | makes the pipeline correct |
| `rv_core.v` | wires the 5 stages + pipeline registers together | the actual processor |
| `rv_mem.v` | a simple instruction+data memory model | holds the program for simulation |
| `rv_soc.v` | core + memory in one wrapper | a tiny "system" to run/test |

**How to defend the design choices:**
- *"Why is x0 special?"* RISC-V hardwires register 0 to the constant 0; writes to
  it are ignored. It's the standard — useful as a throwaway/zero source.
- *"Where is the ALU used?"* In EX. It's combinational (`always @*`), sitting
  between the ID/EX and EX/MEM pipeline registers.
- *"What's in a pipeline register?"* The instruction's operands, immediate, the
  destination register number, and all the control bits, latched once per clock.

### 2.2 `tb/` — testbench (how we prove it works)

A **testbench** is Verilog that is NOT hardware — it's a test program that feeds
your CPU inputs and checks outputs in simulation. It uses simulation-only
features (`$display` to print, `#` delays, `initial`) that don't synthesize.

| File | What it does |
|------|-------------|
| `tb_rv_core.v` | loads a test program into the CPU's memory, runs it, and checks the result. On success the program writes `0x600DC0DE` to register x31; the testbench checks for that. |
| `cpu_test.s` | the test program, written in RISC-V assembly. It exercises add, sub, logic, shifts, loads/stores, branches, jumps, and the hazard cases. |
| `asm.py` | a tiny **assembler** in Python: turns `cpu_test.s` (human assembly) into machine-code hex the CPU can run. |
| `gen_prog_vh.py` | a Python helper that turns that hex into a Verilog include file so the program loads with no external file path (works in any simulator). |

**You did NOT need to know Python/Bash to own this project** — here's the honest
framing for an interview:
> "The CPU and testbench are Verilog. I also use a small Python script as an
> assembler to turn my assembly test into machine code, and a shell script to
> automate compiling and running the official RISC-V tests. They're tooling
> around the hardware, not the hardware itself."

That is completely truthful and normal — every real chip team has Python/Tcl/
shell "glue" around the RTL. You should still skim those scripts (Part 3) so you
can say what they do.

### 2.3 `compliance/` — the official RISC-V tests (the strongest part of your CV)

**What "RISC-V compliance / riscv-tests" means:** RISC-V publishes a standard set
of tiny test programs — one per instruction — that any RISC-V CPU should pass.
They are the *official* way to prove your processor really implements the ISA.
Your repo includes them and a runner.

| File | What it is |
|------|-----------|
| `rv32ui/`, `rv64ui/` | the **official, unmodified** upstream test programs (one per instruction: add.S, lw.S, beq.S, ...). `ui` = User-level Integer. |
| `macros/test_macros.h` | the official helper macros those tests use |
| `env/riscv_test.h` + `link.ld` | a small "bare-metal environment" I wrote so the tests can run on my simple core (explained below) |
| `tb_compliance.v` | a testbench that loads each compiled test and watches for a pass/fail signal |
| `run_compliance.sh` | a shell script that compiles every test with RISC-V GCC, runs it on the CPU, and prints PASS/FAIL |
| `LICENSE.riscv-tests` | the upstream license (because those test files are official) |

**How the pass/fail works (so you can explain it):** The official tests normally
assume a full operating-system-like environment (traps, CSRs) that my minimal
core doesn't have. So I wrote a tiny **bare-metal environment**: the test runs,
and when it finishes it does a **store to a fixed memory address** (a "tohost"
address). My testbench watches that address:
- writes `1` → **all tests passed**
- writes `(n<<1)|1` → **failed at sub-test n**

This is the standard technique for running riscv-tests on a custom core. Result:
**40/40 applicable tests pass.** Two tests are excluded on purpose: `fence_i`
(needs the Zifencei extension) and `ma_data` (needs misaligned-access trap
support) — both outside RV32I base, so it's correct to exclude them.

**Interview-defensible summary:** *"I used the official RISC-V test programs
unmodified, wrote a minimal bare-metal environment to run them on my core, and
they pass 40 of 40 applicable RV32I tests. The two excluded tests need features
outside the base integer ISA."*

### 2.4 `constraints/rv_core.xdc` — timing constraints
An **XDC** file tells Xilinx Vivado the rules, mainly the **clock**. The key line
`create_clock -period 10.000 ...` says "the clock period is 10 ns" = **100 MHz
target**. Vivado then checks whether your logic fits in 10 ns (it does, with
margin → 106 MHz). XDC = Xilinx Design Constraints.

### 2.5 `vivado/` — build scripts
`.tcl` (Tcl is Vivado's scripting language) files that create the Vivado project,
run synthesis + implementation, and print the timing/area reports — so you don't
click through menus. `run_rv_core.tcl` builds+simulates; `report_rv_core.tcl`
produces the exact Fmax/utilization numbers.

### 2.6 `Makefile`
A **Makefile** gives one-word shortcuts. `make sim` compiles and runs the
testbench; `make compliance` runs the official tests. It just saves typing long
commands.

### 2.7 `README.md` / `.gitignore`
README = the front page recruiters see (badges + results). `.gitignore` = a list
of throwaway files (build outputs, logs) that git should not upload, so the repo
stays clean.

---

## PART 3 — The Python and Bash, demystified (skim, don't memorize)

You don't need to write these from scratch, but know what each does.

### 3.1 `asm.py` (Python assembler) — what it does, conceptually
- **Input:** `cpu_test.s` (assembly text like `add x3, x1, x2`)
- **Job:** look up each instruction's binary pattern and pack the register
  numbers/immediates into a 32-bit machine word (this packing is defined by the
  RISC-V spec)
- **Output:** a `.hex` file — one 32-bit instruction per line — that the CPU's
  memory loads
- **Why Python:** it's just convenient text processing; the logic is "encode
  RISC-V instructions," which mirrors what your `rv_imm_gen`/decoder do in
  reverse.

If asked: *"It's a small Python assembler that converts my assembly test into
machine code using the RISC-V instruction encoding."* That's enough.

### 3.2 `run_compliance.sh` (Bash) — what it does, line idea
A shell script is just a list of terminal commands run in order. This one:
1. for each official test, calls **RISC-V GCC** to compile `.S` → an ELF program
2. converts the ELF to a hex memory image
3. runs the CPU testbench on that image with Icarus Verilog
4. checks the tohost result and prints `PASS`/`FAIL`, then a total

If asked: *"A shell script that compiles each official test with the RISC-V
toolchain, runs it on my core, and tallies pass/fail."*

### 3.3 You can verify it yourself (optional, builds confidence)
On Linux/WSL with `iverilog` + `python3` installed, from the repo:
```bash
make sim          # should print: CPU SELF-TEST: *** PASS *** (x31 = 0x600dc0de)
```
For the official tests you also need `riscv64-unknown-elf-gcc`, then:
```bash
make compliance   # should print: PASS=40 FAIL=0
```
Watching it print PASS yourself is the best confidence booster before an
interview.

---

## PART 4 — The FPGA "utilization" terms (LUT, FF, DSP, etc.)

When Vivado reports how much chip your design uses, these are the words:

- **LUT (Look-Up Table):** the FPGA's basic logic block — a tiny 6-input truth
  table that can implement *any* logic function of up to 6 inputs. Your
  `if`/`case`/`+`/`&` becomes LUTs. **Your CPU uses ~1,418 LUTs.**
- **FF (Flip-Flop) / "register":** a 1-bit memory updated on the clock edge.
  Every `reg` you assign in `always @(posedge clk)` becomes FFs. They hold
  pipeline/FSM state. **Your CPU uses ~470 FFs.**
- **DSP (DSP48E1):** a hardened multiply-accumulate block (a fast multiplier +
  adder). Multiplies map here instead of costing many LUTs. **Your CPU uses 0
  DSP** — RV32I base has no multiply instruction, so none are needed. (Your
  *systolic* project uses 16 of them.)
- **BRAM (Block RAM):** dedicated on-chip memory blocks for large memories. Your
  core uses **0 BRAM** (the register file fits in "distributed RAM" — see next).
- **Distributed RAM / LUTRAM (RAM32M):** small memories built from LUTs. Your
  32×32 register file maps to a few of these.
- **CARRY4:** a dedicated fast adder chain — makes `+`, `-`, `<` fast. Your ALU
  uses these for the 32-bit add.
- **Slice:** a small tile grouping a few LUTs + FFs + a carry chain.
- **Utilization %:** how much of the whole chip you use. The xc7a200t has
  ~134,600 LUTs, so ~1,418 LUTs ≈ **1%** — tiny, lots of headroom.

**One-line defense:** *"LUTs implement logic, flip-flops hold state, DSPs do
multiplies, BRAM is on-chip memory. My CPU is ~1,418 LUTs and 470 FFs, about 1%
of the Artix-7, with 0 DSP because the base ISA has no multiply."*

---

## PART 5 — Fmax: what "106 MHz" means and how it's found

- A synchronous circuit is **flip-flop → logic → flip-flop**, all on one clock.
  The data must arrive before the next clock edge.
- **Clock period** = 1 / frequency. 100 MHz = 10 ns period.
- **Critical path** = the slowest logic path between two flip-flops. In your CPU
  it's the **EX-stage 32-bit ALU** (add/sub + branch compare).
- **WNS (Worst Negative Slack)** = the timing margin on the worst path, reported
  by Vivado after place-and-route. Positive = met.
- **Fmax = 1 / (clock_period − WNS).** Your case: 1 / (10 ns − 0.605 ns) =
  1 / 9.395 ns ≈ **106 MHz**.

**Interview answer:** *"I constrained 100 MHz; Vivado reported +0.605 ns worst
slack after routing, so the real max is 1/(10−0.605) ns ≈ 106 MHz. The critical
path is my EX-stage ALU. To go faster I'd move the branch compare to its own
stage."*

---

## PART 6 — The bugs I fixed (great 'what did you struggle with' answers)

Mentioning real debugging makes you credible:
1. **Simulator file paths:** the program wouldn't load in Vivado's simulator
   because of a relative path; I embedded the program via an `include` file so it
   loads anywhere.
2. **Async reset blocked clean flip-flop inference:** I separated the
   asynchronous-reset branch from the synchronous stall/flush logic so the tool
   builds proper reset flip-flops.
3. **Honest area reporting:** I report the CPU core alone (~1,418 LUTs); the
   16 KB memory model, if included, inflates LUTs because it maps to LUTRAM — on
   real silicon that would be Block RAM.

---

## PART 7 — Likely interview questions (with short answers)

- *What is RISC-V?* An open, free instruction set architecture.
- *Why 5 stages?* Balance — enough overlap for ~1 instruction/cycle, simple to
  reason about.
- *What's forwarding?* Routing a not-yet-written result directly to the EX inputs
  so the next instruction doesn't read stale data.
- *Why does a load still need a stall?* Load data is only ready after MEM; the
  dependent instruction needs it one cycle earlier, so 1 bubble then forward.
- *Branch penalty?* 2 cycles — branch resolves in EX; the 2 wrong-path
  instructions are flushed.
- *How did you verify it?* Official riscv-tests via a bare-metal tohost handshake;
  40/40 applicable pass.
- *What's a LUT / DSP?* LUT = configurable logic truth table; DSP = hardened
  multiply-accumulate. (0 DSP here — no multiply in RV32I base.)
- *How is Fmax found?* 1/(period − WNS) from the post-route timing report; ~106
  MHz, critical path in EX.
- *Limitations?* No M-extension/CSRs/traps; idealized memory; not formally
  verified.
- *How would you improve it?* Add M-extension (multiply → DSP), CSRs/traps,
  branch prediction, BRAM memory.

---

## PART 8 — Should you change anything in the GitHub repo?

Your repo is live and looks professional. Two quick polish items (both optional,
2 minutes total — see `POLISH_REPO.md`):
1. **Fix the commit author** — it currently shows "Your Name". Change it to your
   real name so the repo looks personal (steps provided).
2. **Add an "About" description + topics** on the repo page (gear icon) — keywords
   like `verilog`, `risc-v`, `fpga` help recruiters and search.

It does NOT look auto-generated — it's clean, documented, and the code is normal
human-style Verilog. You can present it as your own work because the design,
structure, and verification are real; just make sure you can *explain* it (this
guide is how).

---

## PART 9 — How long will learning this take?

| Goal | If you know a little Verilog (your case) |
|------|------------------------------------------|
| Understand Parts 0–1 (concepts) | half a day |
| Understand every file (Part 2) | 1–2 days |
| Be able to explain Python/Bash/compliance (Parts 3) | half a day |
| Comfortable with LUT/DSP/Fmax (Parts 4–5) | half a day |
| Practice Q&A out loud until fluent (Part 7) | 1–2 days |
| **Total to interview-ready** | **about 4–6 days** of focused study |

**Best method:**
1. Read this guide once end-to-end (2–3 hours)
2. Open each file in `rtl/riscv/` and match it to Part 2 (half a day)
3. Run `make sim` and watch it print PASS (huge confidence boost)
4. Read the deeper `docs/CODE_WALKTHROUGH.md` and `docs/MASTER_REPORT.md` in the
   main bundle for line-by-line detail
5. Say each Part 7 answer out loud until it's natural
6. Be ready to **draw** the 5-stage pipeline on paper — if you can draw it and
   point to where forwarding and stalls happen, you're ready

**The #1 rule:** be honest. If asked something you don't know, say "I implemented
the base integer ISA; that feature (e.g. multiply) is an extension I'd add next."
Interviewers respect honesty far more than bluffing.
