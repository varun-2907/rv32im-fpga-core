# RV32IM FPGA Core

A synthesizable, five-stage RV32IM RISC-V processor targeting Icarus Verilog
simulation and FPGA implementations. The project includes both a pipelined
implementation and a single-cycle reference core, a custom assembler, and
self-checking regression testbenches.

![Language](https://img.shields.io/badge/Language-Verilog--2001-blue)
![Tool](https://img.shields.io/badge/Tool-Icarus%20Verilog-orange)
![Status](https://img.shields.io/badge/Status-Simulation%20Verified-brightgreen)
[![License: MIT](https://img.shields.io/badge/License-MIT-yellow.svg)](https://opensource.org/licenses/MIT)

## Architecture overview

The pipelined core is divided into five stages:

1. **Fetch** loads a 32-bit instruction from byte-addressed instruction memory.
2. **Decode** extracts register operands and control fields, reads the register
   file, and identifies the instruction.
3. **Execute** performs RV32I arithmetic and logic operations, branch/jump
   target calculations, and RV32M multiplication or division operations.
4. **Memory** accesses byte-addressable data memory and handles memory-mapped
   LED and switch I/O.
5. **Writeback** writes the final ALU, load, multiplication/division, or link
   result to the register file.

The RTL is organized across `rtl/fetch.v`, `rtl/decode.v`, `rtl/execute.v`,
`rtl/memory_stage.v`, `rtl/writeback.v`, and `rtl/riscv_pipe.v`. Data forwarding
resolves eligible register dependencies, load-use hazards introduce pipeline
stalls, and taken branches or jumps flush incorrectly fetched instructions.
Fault conditions stop the core rather than continuing with undefined results.

![RV32IM pipeline architecture diagram](docs/ARCHITECTURE%20OF%20RISC%20V_FIG_1.png)

## Features

### ISA support

- Full RV32I base instruction set
- RV32M instructions: `mul`, `mulh`, `mulhsu`, `mulhu`, `div`, `divu`,
  `rem`, and `remu`
- Labeled branches and jumps through the custom assembler
- 32-bit register file and conventional RISC-V register ABI names

### Pipeline

- Five-stage Fetch, Decode, Execute, Memory, and Writeback pipeline
- Register forwarding to reduce data hazards
- Load-use pipeline stalling
- Branch and jump flushing on taken control transfers
- Multicycle 32-cycle shift-subtract restoring divider
- Halting behavior for illegal instructions and memory faults

### Memory and I/O

- Byte-addressable data memory
- Byte, halfword, and word loads and stores
- Misaligned-access detection
- Illegal-instruction detection
- Memory-mapped LED output and switch input
- Board-level wrapper in `rtl/rv32im_fpga_top.v`

### Tooling

- Two-pass Python assembler in `tools/assemble.py` for labels and branch/jump offsets
- Generated hex files consumed by Verilog `$readmemh`
- Automated build-and-run regression runner in `tools/test_runner.py`
- Interactive terminal-to-waveform runner in `tools/run.py`
- Single-cycle `rtl/riscv_top.v` reference implementation alongside the pipeline

## Repository structure

```text
.
|-- rtl/                     Processor stages, cores, divider, FPGA wrapper
|-- tb/                      Self-checking benches and compliance harness
|-- asm/                     RISC-V assembly programs
|-- mem/                     Hex instruction images loaded by the RTL
|-- tools/
|   |-- assemble.py          Two-pass RV32I/RV32M assembler
|   |-- bin_to_mem.py        Bare-metal binary to $readmemh image converter
|   |-- test_runner.py       Builds and runs the RTL regression suite
|   `-- run.py               Interactive assembly, simulation, and GTKWave runner
|-- docs/
|   |-- FPGA_GUIDE.md        FPGA and memory-map integration guide
|   |-- RISCV_COMPLIANCE.md  RV32IM architectural test integration guide
|   `-- ARCHITECTURE ...png  Pipeline architecture diagram
|-- README.md
|-- LICENSE
`-- .gitignore
```

## Getting started

### Prerequisites

- [Icarus Verilog](http://iverilog.icarus.com/) (`iverilog` and `vvp`)
- Python 3
- Optional: [GTKWave](https://gtkwave.sourceforge.net/) for viewing waveforms

Verify that the required tools are on `PATH`:

```powershell
iverilog -V
vvp -V
python --version
```

### Assemble a program

```powershell
python tools/assemble.py asm/input.asm mem/program.mem
```

The assembler writes one 32-bit hex instruction per line in
`mem/program.mem`, ready for the fetch stage's `$readmemh` loading when run
from the repository root.

### Run the full regression suite

```powershell
python tools/test_runner.py
```

The runner creates the `build/` directory, compiles each registered testbench
with Verilog-2001 support, runs it with `vvp`, and reports a pass/fail summary.
Each testbench also writes a VCD waveform from its top-level scope to the
repository root.

### RV32IM architectural compliance

See [docs/RISCV_COMPLIANCE.md](docs/RISCV_COMPLIANCE.md) for the official
RISC-V ACT4 setup, bare-metal compiler/linker flow, ELF-to-memory conversion,
simulation harness, signature capture, and known unsupported architectural
features. The existing directed regressions are not compliance certification.

### Run an interactive quick test

```powershell
python tools/run.py
```

Enter assembly instructions in the terminal and type `END` when finished.
The runner saves the program under `asm/` and `mem/`, simulates it, and
attempts to open `quick_program.vcd` in GTKWave.

## Writing and assembling programs

Assembly supports labels and branch targets resolved over two passes. For
example:

```asm
addi x1, x0, 3

loop:
addi x1, x1, -1
bne x1, x0, loop
```

Save this as `asm/program.asm`, then assemble it:

```powershell
python tools/assemble.py asm/program.asm mem/program.mem
```

Comments begin with `#`. Register names may use the ABI names shown above or
numeric names such as `x1`.

## Example: matrix multiplication

Matrix multiplication is a practical target for this processor: an `n x n`
matrix multiply repeatedly loads two operands, computes a multiply-accumulate
step, and stores the resulting output element. Matmul-style assembly sequences
containing `addi`, `mul`, `lw`, `sw`, and `add` operations have been verified
correct on both the single-cycle and pipelined cores.

The following snippet illustrates one multiply-accumulate step:

```asm
lw   x10, 0(x5)   # Load A[i][k]
lw   x11, 0(x6)   # Load B[k][j]
lw   x13, 0(x7)   # Load accumulator C[i][j]
mul  x12, x10, x11
add  x13, x13, x12
sw   x13, 0(x7)   # Store the updated result
```

This is illustrative rather than a complete loop. A full implementation adds
address calculations and nested loop control to compute and store the entire
matrix.

## Regression testing

`tools/test_runner.py` builds and runs 26 self-checking Verilog
testbenches. Coverage includes individual stages, pipeline data and load-use
hazards, branch and jump flushing, branch/jump misalignment, the divider's
edge cases, nested loops, reset and boundary behavior, RV32M operations,
single-cycle comparison, and FPGA LED/switch I/O.

Generated executables are written to `build/`, and failures print the relevant
testbench name and simulator output.

## FPGA target

The RTL is designed for FPGA deployment, with board-level integration in
`rtl/rv32im_fpga_top.v`. Memory-mapped data addresses expose LED output and
switch input through `rtl/memory_stage.v`; exact address assignments are
documented in `docs/FPGA_GUIDE.md`.

Current validation is in Icarus Verilog and GTKWave simulation. Physical FPGA
board bring-up is pending, so the project should be described as FPGA-ready
design work rather than hardware-tested FPGA hardware.

<!--
Target board: `[BOARD NAME]`
Pin constraints: `[constraints-file.xdc]`
-->

## Known limitations and roadmap

- Control and Status Registers (CSRs) are not implemented.
- Interrupt and exception handling are not implemented.
- Floating-point instructions are not supported.
- The restoring divider is multicycle and 32 cycles, rather than pipelined.
- FPGA resource and timing details depend on the selected board and synthesis
  toolchain.

Additional instruction coverage, bus integration, formal verification, and
documented board support are suitable future contributions.

## License

This project is licensed under the [MIT License](https://opensource.org/licenses/MIT).
Save the following text as `LICENSE`:

```text
MIT License

Copyright (c) 2026 VARUN KAKARLA

Permission is hereby granted, free of charge, to any person obtaining a copy
of this software and associated documentation files (the "Software"), to deal
in the Software without restriction, including without limitation the rights
to use, copy, modify, merge, publish, distribute, sublicense, and/or sell
copies of the Software, and to permit persons to whom the Software is
furnished to do so, subject to the following conditions:

The above copyright notice and this permission notice shall be included in all
copies or substantial portions of the Software.

THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE
AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM,
OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE
SOFTWARE.
```
