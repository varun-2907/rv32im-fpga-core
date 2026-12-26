# RV32IM FPGA Core Guide

## Target and scope

The FPGA build targets the 32-bit `RV32IM` unprivileged ISA: RV32I plus the
integer multiplication/division extension. It is a five-stage pipeline with
forwarding, load-use stalls, branch/jump flushing, and a multicycle divider.
`ECALL`, `EBREAK`, illegal encodings, misaligned control targets, and invalid
data-memory accesses stop the core and assert `core_halted`; this project does
not implement machine-mode trap CSRs or a privileged architecture.

The generic top is `rv32im_fpga_top` in `rtl/rv32im_fpga_top.v`. It has no
board-specific pin assignments because the FPGA board has not been selected.
Its default program, `mem/fpga_demo.mem`, transmits `A` once and mirrors the
switch inputs to the LEDs.

## Supported instructions

The assembler and core cover:

- Integer register operations: `add`, `sub`, `sll`, `slt`, `sltu`, `xor`,
  `srl`, `sra`, `or`, and `and`
- Integer immediate operations: `addi`, `slti`, `sltiu`, `xori`, `ori`,
  `andi`, `slli`, `srli`, and `srai`
- Upper-immediate and PC-relative operations: `lui`, `auipc`
- Loads/stores: `lb`, `lh`, `lw`, `lbu`, `lhu`, `sb`, `sh`, `sw`
- Conditional branches: `beq`, `bne`, `blt`, `bge`, `bltu`, `bgeu`
- Control flow: `jal`, `jalr`
- RV32M: `mul`, `mulh`, `mulhsu`, `mulhu`, `div`, `divu`, `rem`, `remu`
- `fence` (a no-op for this in-order, single-hart core), `nop`, `ecall`, and
  `ebreak`

This is not the full RISC-V ecosystem: compressed, floating-point, atomic,
CSR/Zicsr, and privileged machine/supervisor modes are not implemented.
`ECALL`/`EBREAK` halt rather than entering a machine-mode exception handler.

## FPGA top-level ports

| Port | Direction | Description |
|---|---|---|
| `clk` | Input | Board clock. |
| `reset_n` | Input | Active-low reset; assertion is asynchronous and release is synchronized to `clk`. |
| `switches[7:0]` | Input | Memory-mapped switch input. |
| `step_button` | Input | Button input; synchronized, debounced, and edge-detected for one-cycle stepping. |
| `leds[7:0]` | Output | Memory-mapped LED output. |
| `core_halted` | Output | Asserted on `ECALL`, `EBREAK`, or illegal instruction. |

The FPGA wrapper defaults to a 2 Hz core clock, assuming a 100 MHz board
clock. Set `BOARD_CLK_HZ` to the actual input frequency; set `SLOW_CORE_HZ`
to the desired free-run rate. `DEBOUNCE_CYCLES` defaults to 10 ms of board
clock cycles (`BOARD_CLK_HZ / 100`). `switches[7]` selects single-step mode
when high; each debounced `step_button` press advances one core rising edge.

## Memory map

Instruction and data memories are initialized from files and have configurable
depth. Defaults are 256 32-bit words each. Data RAM is byte-addressed and
supports byte, halfword, and word operations.

| Address | Access | Function |
|---|---|---|
| `0x00000000`–`0x000003FF` | Load/store | Default 1 KiB data RAM |
| `0x10000010` | Load/store | LED register; writes update `leds[7:0]` |
| `0x10000014` | Load | `switches[7:0]` |

## Vivado setup

1. Create a Vivado RTL project for the exact FPGA part on your board.
2. Add these design sources:
   - `rtl/rv32im_fpga_top.v`
   - `rtl/clock_control.v`
   - `rtl/riscv_pipe.v`
   - `rtl/fetch.v`
   - `rtl/decode.v`
   - `rtl/execute.v`
   - `rtl/memory_stage.v`
   - `rtl/writeback.v`
   - `rtl/rv32m_divider.v`
3. Add `mem/fpga_demo.mem` as a project source and make sure the path
   used by `$readmemh` resolves during synthesis and implementation.
4. Set `rv32im_fpga_top` as the top module.
5. Use the demo memory image, or set `PROGRAM_FILE` to match the project.
6. Add an XDC file with the correct package pins and I/O standards for the
   board's clock, reset, switches, and LEDs.
7. Add a clock constraint using the actual board clock. For a 100 MHz clock,
   the period is 10.000 ns; do not use this value unless it matches the board.
   Also constrain the registered `clock_control/core_clk` as a generated
   clock for free-run operation. Review timing at the fastest single-step
   interval as well; the step clock is event-driven.
8. Run synthesis, implementation, and timing analysis. Resolve all timing,
   pin, and memory-inference warnings before programming the FPGA.

No XDC pin map is included because pin assignments and I/O standards depend on
the exact board. Do not program the FPGA with guessed pin assignments. The
available environment has Icarus Verilog but no Vivado or Yosys installation,
so synthesis, timing closure, and bitstream generation remain unverified.

## Building a program

The included assembler accepts the supported mnemonics and ABI register names:

```powershell
python tools/assemble.py asm/my_program.asm mem/program.mem
```

The assembler emits one 32-bit hexadecimal instruction per line. Copy/update
`mem/program.mem` in the Vivado project and rerun implementation to load a new
program.

Example LED output program:

```asm
lui  t0, 0x10000
addi t1, zero, 165
sw   t1, 16(t0)
ecall
```

This sends ASCII `A`.

## Simulation checks

Run all directed RTL regressions from the project directory:

```powershell
python tools/test_runner.py
```

The runner compiles and executes all 26 testbenches and writes executables
under `build/`, including reset, randomized ALU, divider cancel/reset,
and directed pipeline/FPGA I/O checks. Individual test commands remain useful
for focused debugging:

From PowerShell in the project directory:

```powershell
python tools/assemble.py asm/rv32im_test.asm mem/rv32im_test.mem
iverilog -g2001 -s tb_pipe_rv32im -o pipe_rv32im_check.vvp rtl/riscv_pipe.v rtl/fetch.v rtl/decode.v rtl/execute.v rtl/memory_stage.v rtl/writeback.v rtl/rv32m_divider.v tb/tb_pipe_rv32im.v
vvp pipe_rv32im_check.vvp
```

The test checks integer arithmetic, M-extension operations (including divide
by zero and signed overflow), branches, jumps, and byte/halfword memory
operations. `tb/tb_fpga_io.v` separately checks memory-mapped switches/LEDs.

Short `$readmemh` test files can produce an Icarus warning that the file has
fewer words than the memory depth. The memory is initialized before loading;
this warning is expected for the small test fixtures.

## Remaining before a board demonstration

- Select the exact board and provide its clock frequency and pinout so a valid
  XDC file and exact Vivado project settings can be prepared.
- Run Vivado synthesis/implementation for that part and review utilization and
  timing reports. This environment has simulation tools but no board-specific
  Vivado project or constraints to verify a bitstream.
- Decide whether a machine-mode trap handler or larger/external memory is
  required for the intended demonstration.
- Run a public RV32IM architectural compliance suite before describing the core
  as ISA-compliant. The included directed tests are useful regression tests,
  not a complete compliance certification.
