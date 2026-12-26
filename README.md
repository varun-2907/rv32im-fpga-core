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

The RTL is organized across `fetch.v`, `decode.v`, `execute.v`,
`memory_stage.v`, `writeback.v`, and `riscv_pipe.v`. Data forwarding resolves
eligible register dependencies, load-use hazards introduce pipeline stalls,
and taken branches or jumps flush incorrectly fetched instructions. Fault
conditions stop the core rather than continuing with undefined results.

![RV32IM pipeline architecture diagram](ARCHITECTURE%20OF%20RISC%20V_FIG_1.png)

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
- Board-level wrapper in `rv32im_fpga_top.v`

### Tooling

- Two-pass Python assembler for labels and branch/jump offsets
- Generated hex files consumed by Verilog `$readmemh`
- Automated build-and-run regression runner
- Interactive terminal-to-waveform runner
- Single-cycle `riscv_top.v` reference implementation alongside the pipeline

## Repository structure

```text
.
|-- fetch.v                  Fetch stage and instruction-memory interface
|-- decode.v                 Decode logic and register-file read
|-- execute.v                ALU, branches, jumps, and execute results
|-- memory_stage.v           Data memory and memory-mapped I/O
|-- writeback.v              Register-file writeback
|-- riscv_pipe.v             Pipelined core integration
|-- rv32m_divider.v          32-cycle restoring division unit
|-- riscv_top.v              Single-cycle reference implementation
|-- rv32im_fpga_top.v        FPGA board-level wrapper
|-- assemble.py              Two-pass RV32I/RV32M assembler
|-- test_runner.py           Builds and runs the RTL regression suite
|-- run.py                   Interactive assembly, simulation, and GTKWave runner
|-- tb_*.v                   Stage and pipeline testbenches
|-- *.asm / *.mem            Assembly sources and generated instruction hex
`-- FPGA_GUIDE.md            FPGA and memory-map integration notes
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
python assemble.py input.asm program.mem
```

The assembler writes one 32-bit hex instruction per line in
`program.mem`, ready for the fetch stage's `$readmemh` loading.

### Run the full regression suite

```powershell
python test_runner.py
```

The runner creates the `build/` directory, compiles each registered testbench
with Verilog-2001 support, runs it with `vvp`, and reports a pass/fail summary.

### Run an interactive quick test

```powershell
python run.py
```

Enter assembly instructions in the terminal and type `END` when finished.
The runner assembles the input, creates `quick_program.mem`, simulates it,
and attempts to open `quick_program.vcd` in GTKWave.

## Writing and assembling programs

Assembly supports labels and branch targets resolved over two passes. For
example:

```asm
addi x1, x0, 3

loop:
addi x1, x1, -1
bne x1, x0, loop
```

Save this as `program.asm`, then assemble it:

```powershell
python assemble.py program.asm program.mem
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

`test_runner.py` builds and runs 26 self-checking Verilog
testbenches. Coverage includes individual stages, pipeline data and load-use
hazards, branch and jump flushing, branch/jump misalignment, the divider's
edge cases, nested loops, reset and boundary behavior, RV32M operations,
single-cycle comparison, and FPGA LED/switch I/O.

Generated executables are written to `build/`, and failures print the relevant
testbench name and simulator output.

## FPGA target

The RTL is designed for FPGA deployment, with board-level integration in
`rv32im_fpga_top.v`. Memory-mapped data addresses expose LED output and switch
input through `memory_stage.v`; exact address assignments are documented in
`FPGA_GUIDE.md`.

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
