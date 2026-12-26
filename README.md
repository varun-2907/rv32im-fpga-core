# RV32IM FPGA Core

A synthesizable, five-stage RV32IM RISC-V processor targeting Icarus Verilog
simulation and FPGA implementations. The project includes both a pipelined
implementation and a single-cycle reference core, a custom assembler, and
self-checking regression testbenches.

The verified design includes pipeline forwarding and hazard stalls, a
multicycle divider, memory-mapped I/O, a matrix-multiplication demo, and clock
control. All 27 registered simulation tests pass with Icarus Verilog; current
results are summarized below.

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

![RV32IM pipeline architecture diagram](docs/architecture.png)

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
|-- tb/                      Self-checking benches and compliance scaffold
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
|   `-- architecture.png    Pipeline architecture diagram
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

## Verification Methodology and Flow

### 1. Introduction

Processor verification checks both **what** each instruction computes and
**when** its result becomes visible in the pipeline. Tests compare architectural
register and memory state with expected values, while pipeline tests exercise
hazards, forwarding, stalls, and control-flow flushes. Together these checks
help detect instruction, datapath, and timing-control defects before FPGA
integration.

### 2. Overall Verification Flow

The directed functional-test path is:

```text
Test program
    |
    v
Assembly source (.asm)
    |
    v
Custom assembler (tools/assemble.py)
    |
    v
Machine-code image (.mem)
    |
    v
Instruction memory ($readmemh)
    |
    v
RTL simulation (Icarus Verilog or ModelSim)
    |
    +----> VCD waveform analysis (GTKWave)
    |
    v
Register and memory result checks (PASS/FAIL)
```

### 3. Testbench Architecture

Each Verilog testbench instantiates a processor stage, core, or FPGA wrapper
and supplies a clock and reset. Core tests select a program image using the
RTL's `MEM_FILE` parameter; the fetch stage initializes instruction memory
with `$readmemh`. Test programs are assembled into one 32-bit word per line.

After reset, the testbench runs the design for the required cycles or until
the core halts. It checks expected register values, data-memory words,
peripheral outputs, or control behavior using testbench assertions and
hierarchical signal access. A successful test prints `PASS`; a mismatch prints
`FAIL`. The separate compliance harness can initialize data memory from the
same image and writes status, register, and signature dump files.

### 4. Instruction-Level Verification

Directed tests exercise the implemented instruction families:

| Instruction group | Verification focus |
|---|---|
| Integer arithmetic | `ADD`, `SUB`, `SLT`, `SLTU`; signed and unsigned comparisons and boundary values |
| Logical and shifts | `AND`, `OR`, `XOR`, `SLL`, `SRL`, `SRA`; shift amounts and sign behavior |
| Immediate operations | Arithmetic, logical, comparison, and shift immediates; sign extension |
| Upper-immediate operations | `LUI` and `AUIPC`; immediate placement and PC-relative calculation |
| Loads and stores | Byte, halfword, and word widths; signed/unsigned loads; load-use sequences |
| Branches and jumps | Conditional comparisons, `JAL`/`JALR` targets and link values, and wrong-path flushing |
| RV32M | `MUL`, `MULH`, `MULHSU`, `MULHU`, `DIV`, `DIVU`, `REM`, and `REMU`, including division edge cases |

The existing fixtures include tests such as `asm/rv32im_test.asm`,
`asm/load_test.asm`, and `asm/branch_test.asm`; their machine-code images are
under `mem/`.

### 5. Pipeline Verification

The five stages are **IF** (instruction fetch), **ID** (decode/register read),
**EX** (execute), **MEM** (data memory), and **WB** (register writeback).
Pipeline registers carry instruction data and control state between stages.
Tests check externally visible results and exercise the stage interactions
that affect those results.

The pipeline uses these forwarding paths:

- **MEM-to-EX:** forwards a newest non-load result to a matching EX operand.
- **WB-to-EX:** forwards the writeback result when there is no newer MEM value.
- **Store data:** forwards the second source operand used by a store.
- **Branch operands:** branch comparisons use the forwarded EX operands.

For a load-use dependency, the load value is not yet available from the MEM
forwarding path. The hazard unit detects a match between the load destination
and the following instruction's source register, stalls fetch/decode, and
inserts a bubble before execution continues. `tb_pipe_load` and
`tb_pipe_hazard` exercise load-use and data-hazard behavior.

### 6. Waveform-Based Debugging

Each testbench calls `$dumpfile` and `$dumpvars(0, <testbench>)` to create a
VCD containing its top-level hierarchy. Open a generated waveform from the
repository root, for example:

```powershell
gtkwave tb_pipe_hazard.vcd
```

Useful signals include:

- **Fetch:** `PC_F`, `Instr_F`, `PCPlus4_F`
- **Decode/register file:** `Instr_D_reg`, `RS1_D`, `RS2_D`, `RD_D`,
  `Imm_D`, `u_decode.regfile`
- **Execute/forwarding:** `ForwardRS1_E`, `ForwardRS2_E`, ALU operands,
  `ALUResult_E`, `BranchTaken_E`
- **Hazards/control:** `LoadUseStall`, `Stall_F`, `Stall_Div`, `Flush_Pipe`
- **Memory:** `ALUResult_M_reg`, `MemRead_M_reg`, `MemWrite_M_reg`,
  `WriteData_M_reg`, `ReadData_M`, `u_memory.dmem`
- **Writeback:** `RegWrite_W`, `RD_W`, `WriteData_W`

Internal names are hierarchical RTL signals and may change with RTL
refactoring. Follow the signal from one stage to the next to locate incorrect
operands, missing stalls, unexpected flushes, or incorrect writeback.

### 7. Automated Regression Testing

Run the registered directed regression suite from the repository root:

```powershell
python tools/test_runner.py
```

The runner compiles each of its 27 registered testbenches with Icarus Verilog,
executes the resulting simulations with `vvp`, and reports a per-test
PASS/FAIL summary. It treats a nonzero simulator exit or a `FAIL` message as a
failure. Compiled executables are written under `build/`; testbench VCD files
are written to the working directory. ModelSim can be used to compile and run
individual testbenches as an alternative simulator. `tb_rv32im.v` is
registered as `single_cycle_rv32im`, adding RV32IM coverage on the single-cycle
reference core. `tb_compliance.v` is the one unintegrated scaffold and is not
part of the automated suite.

### 8. Verification Results

| Verification category | Test description | Result/status |
|---|---|---|
| Registered RTL regression | Run all 27 cases through `tools/test_runner.py` | PASS (27/27) |
| Single-cycle RV32IM | `tb_rv32im.v` against `riscv_top` | Included in the registered regression |
| Compliance scaffold | `tb_compliance.v`; no generated ACT4 vectors/configuration | Not part of the automated suite |
| Official ACT4 compliance | Run the configured RV32IM architectural test set | Pending; no official results |
| FPGA hardware validation | Test on a selected board | Pending |

No official compliance percentage is available until the complete selected
ACT4 test list has been executed and classified.

### 9. Current Limitations

- CSR instructions and machine/supervisor privilege modes are not implemented.
- Interrupt handling and architectural trap/exception entry are not implemented.
  `ECALL` and `EBREAK` halt the core rather than entering a trap handler.
- Misaligned data accesses and misaligned control targets halt the core; they
  do not complete architectural exception handling.
- Atomic (A), compressed (C), and floating-point (F/D) extensions are not
  implemented. `FENCE.I` is also unsupported.
- Default instruction and data memories are each 256 words (1 KiB). Testbench
  parameters can increase simulation memory, but the FPGA configuration must
  be sized for its intended program and data.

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

## Future Work

### RISC-V architectural compliance

Run ACT4 with a DUT-specific RV32IM configuration and record the results for
every selected test; there are no official ACT4 results or compliance
percentage yet. The compliance testbench is unintegrated scaffolding, is not
registered in `tools/test_runner.py`, and has no checked-in ACT4 vectors or
configuration. Follow [docs/RISCV_COMPLIANCE.md](docs/RISCV_COMPLIANCE.md) for
the planned setup and ELF-to-memory workflow; do not claim certification
before completing the run.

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
