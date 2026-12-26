# RV32IM Architectural Compliance Workflow

This is a bare-metal test flow for the existing pipeline. It does not add
instructions, traps, CSRs, or a new bus to the processor. ACT4 produces
architectural test ELFs; the existing RTL simulator runs each image and the
testbench records its result and signature.

## What the RTL implements

The decoder implements the RV32I integer instruction families:

- `LUI`, `AUIPC`, `JAL`, `JALR`
- `BEQ`, `BNE`, `BLT`, `BGE`, `BLTU`, `BGEU`
- `LB`, `LH`, `LW`, `LBU`, `LHU`, `SB`, `SH`, `SW`
- `ADDI`, `SLTI`, `SLTIU`, `XORI`, `ORI`, `ANDI`, `SLLI`, `SRLI`, `SRAI`
- `ADD`, `SUB`, `SLL`, `SLT`, `SLTU`, `XOR`, `SRL`, `SRA`, `OR`, `AND`
- `FENCE` is accepted as a no-op; the assembler's `fence` emits the
  ordinary `FENCE` encoding.

All eight RV32M operations are decoded and implemented: `MUL`, `MULH`,
`MULHSU`, `MULHU`, `DIV`, `DIVU`, `REM`, and `REMU`. The RTL explicitly
handles divide-by-zero and signed-division overflow.

This list describes decoded behavior, not certification. In particular:

- `FENCE` does not provide an externally observable ordering action in this
  single-hart core, and its reserved fields are not fully validated.
  `FENCE.I` is not implemented.
- Misaligned data accesses and misaligned taken control transfers stop the
  core; the processor has no architectural trap handler to report the
  required exception. Aligned byte/halfword/word operations are supported.
- Instruction fetches outside instruction memory return a NOP rather than
  raising an instruction-access fault. The default memories are only 256
  words (1 KiB); sizes are parameters.
- `ECALL` and `EBREAK` stop the core. They do not enter a privilege mode or
  write trap CSRs. Other SYSTEM encodings, including CSR instructions,
  `MRET`, and `WFI`, are illegal.
- There are no CSRs, privilege modes, interrupts, atomics, compressed
  instructions, or floating-point instructions.

Consequently, tests which require traps, CSRs, privilege, interrupts, or
unsupported extensions must be excluded from the selected DUT profile, not
counted as failures of the RV32IM test set. The misalignment/fault behavior
is a known limitation to record even if those tests are excluded.

## Framework choice

Use the current [RISC-V Architectural Certification Tests (ACT)](
https://github.com/riscv/riscv-arch-test) with ACT4 for architectural
certification. ACT4 generates self-checking ELFs using the configured Sail
reference model. **RISCOF is deprecated by the current project.** A custom
simulation command/plugin is still needed to run those ELFs on this RTL.

The separate [riscv-tests](https://github.com/riscv-software-src/riscv-tests)
repository is optional supplementary testing, not a prerequisite for ACT4.
Its `rv32ui-p-*` and `rv32um-p-*` tests are useful for additional integer and
M-extension regression. They are older self-checking tests and do not replace
the architectural certification suite.

## Tools and host setup

The target is a bare-metal RV32IM machine; **a RISC-V Linux system is not
needed**. Keep using Icarus Verilog or ModelSim to execute the machine code.
The compiler emits ELF for a freestanding target (`rv32im` / `ilp32`), not a
Linux executable.

ACT4's current documented generator dependencies include `make`, Python
(or `uv`), Ruby/Bundler for the unified database, a RISC-V GCC/binutils or
LLVM toolchain, and the RISC-V Sail reference model. Its documented supported
tool versions change; follow the upstream
[ACT4 getting-started instructions](https://github.com/riscv/riscv-arch-test#prerequisites)
and pin the repository revision and tool versions used for a report.

On Windows, the simulator and conversion/run commands below can run in
PowerShell. For ACT4 generation, use a compatible native toolchain or a
WSL2/Linux environment if the required `make`, Ruby, and Sail tools are not
available natively. WSL2 is only a host build environment; the tests still
target this bare-metal RTL and do not boot Linux. The older riscv-tests
`autoconf`/`configure` build is also easiest in WSL2 or another POSIX host.

Verify the bare-metal compiler/binutils are on `PATH`:

```powershell
riscv64-unknown-elf-gcc --version
riscv64-unknown-elf-objcopy --version
riscv64-unknown-elf-nm --version
iverilog -V
vvp -V
```

The compiler's name can differ by distribution. Use the matching `objcopy`
and `nm` executables from that same toolchain.

## Configure ACT4 for this DUT

1. Check out `riscv-arch-test` and its documented dependencies. Keep the
   framework outside this CPU repository if preferred.
2. Create a DUT config directory containing ACT4's `test_config.yaml`,
   UDB configuration, `rvmodel_macros.h`, `link.ld`, and Sail/header configs.
   Start from the upstream example configuration and change it to this
   implementation; do not copy the Sail reference-core profile unchanged.
3. Describe RV32I plus M only, XLEN=32, one hart, no C, no F/D, no A, no CSR
   or privileged extensions. Disable privileged tests. Confirm the generated
   test list contains the intended I and M tests and excludes unsupported
   extensions before treating its denominator as the RV32IM suite.
4. Use a DUT macro implementation with distinct success/failure markers
   followed by `EBREAK`. For example, if compatible with the ACT4 macro
   interface:

   ```c
   #define RVMODEL_HALT_PASS \
       li x31, 1; \
       ebreak
   #define RVMODEL_HALT_FAIL \
       li x31, 2; \
       ebreak
   ```

   The simulation harness checks x31 for these values after the pipeline
   drains. Preserve any additional definitions required by the pinned ACT4
   version. Do not use the same marker for both outcomes.
5. Set the linker memory origin to the reset PC (zero for this core) and
   keep the complete test image within the configured instruction/data
   memory. ACT4's linker has additional required sections and symbols:
   `ENTRY(rvtest_entry_point)`, `.text.init`, `.text.rvtest`, `.rodata`,
   `.data`, `.bss` with `__bss_start`/`__bss_end`, stack symbols, and
   `.text.rvmodel` after the data and stack. Use the current upstream example
   as the starting point. Keep its stack size small enough for this DUT and
   make the Sail memory map agree with the linker.

The ACT4 README documents these config files, required linker sections,
`RVMODEL_HALT_PASS`/`RVMODEL_HALT_FAIL`, and current command-line options.
For example, with the DUT's `test_config.yaml` path set:

```sh
CONFIG_FILES=config/cores/local/rv32im/test_config.yaml make --jobs 4
```

Use the exact `EXTENSIONS` names supported by the checked-out ACT4 version
only if you need to filter generation. The DUT UDB profile is the authoritative
capability selection. Inspect ACT4's generated ELF list and record the exact
included test names; a build succeeding is not evidence that the core passed.

### Startup code and linker map

For a small hand-written bare-metal test, a reset entry normally initializes
`sp` to the top of RAM, initializes `gp` if small-data sections are used,
zeros `__bss_start` through `__bss_end`, and jumps to the test entry. Use
`-nostdlib` so no Linux CRT, syscalls, or hosted runtime are linked. Use
`-march=rv32im -mabi=ilp32`; do not enable `c`, so instruction addresses stay
four-byte aligned. Let ACT4's own entry/startup macros perform its required
initialization when running ACT4 tests.

For a simple non-ACT test, a minimal linker layout can look like this. ACT4
ELFs need the additional section layout and entry point described above, so
adapt the upstream ACT4 linker script instead of using this short example.

```ld
OUTPUT_ARCH("riscv")
ENTRY(_start)
MEMORY {
    RAM (rwx) : ORIGIN = 0x00000000, LENGTH = 32K
}
SECTIONS {
    . = ORIGIN(RAM);
    .text.init : { KEEP(*(.text.init)) } > RAM
    .text : { *(.text .text.*) } > RAM
    .rodata : { *(.rodata .rodata.*) } > RAM
    .data : { *(.data .data.*) } > RAM
    .bss (NOLOAD) : {
        __bss_start = .;
        *(.bss .bss.*) *(COMMON)
        __bss_end = .;
    } > RAM
    . = ALIGN(16);
    __stack_bottom = ORIGIN(RAM) + LENGTH(RAM) - 0x100;
    __stack_top = ORIGIN(RAM) + LENGTH(RAM);
}
```

A corresponding minimal startup for a `main` entry is:

```asm
.section .text.init
.globl _start
_start:
    la sp, __stack_top
    la t0, __bss_start
    la t1, __bss_end
1:
    bgeu t0, t1, 2f
    sw zero, 0(t0)
    addi t0, t0, 4
    j 1b
2:
    call main
    ebreak
3:
    j 3b
```

Compile simple examples with `-msmall-data-limit=0` unless the linker script
and startup also provide `gp` setup. Define a signature buffer explicitly in
the linked address space when using a custom test:

```asm
.section .bss
.balign 4
.globl begin_signature
begin_signature:
    .space 128
.globl end_signature
end_signature:
```

The test writes its result words between those labels. The BSS is zeroed by
startup and the testbench extracts the bounds from the ELF symbols. ACT4 has
its own signature conventions; use the framework-provided symbols for those
ELFs rather than defining a second buffer.

The current RTL has independent instruction and data arrays, both indexed
from byte address zero, so the testbench loads the same flat image into both.
This supports the usual linked image where code and data have addresses in
the same address space. Choose `RAM_ORIGIN = TEST_BASE = 0`, and keep the
image and runtime data within the configured array bounds. The default
pipeline memory parameters cover only 1 KiB; the supplied testbench raises
them to 32 KiB for simulation. This is a simulation setting, not a change to
the FPGA wrapper's capacity.

## ELF to simulation image

ACT4 outputs self-checking ELF files under its configured work directory.
For each ELF:

```powershell
riscv64-unknown-elf-objcopy -O binary --gap-fill=0 test.elf build/compliance/test.bin
python tools/bin_to_mem.py build/compliance/test.bin build/compliance/test.mem
```

The converter packs each group of four bytes as one little-endian 32-bit word,
matching `$readmemh` and the core's byte-addressed PC. It pads a final partial
word with zero bytes. The linked binary must start at address zero; if it has
a nonzero load address, fix the linker map or explicitly account for that
address rather than silently loading it at PC zero. The same `test.mem` is
used to initialize instruction memory and data memory. BSS is initially zero
in the RTL.

The added `DMEM_FILE` parameter only initializes simulation data memory; its
default is empty and the existing zero-initialized behavior is unchanged.

## Run and capture results

Create `build/compliance/` and put the converted file at
`build/compliance/test.mem`. Compile and run the pipeline harness from the
repository root:

```powershell
New-Item -ItemType Directory -Force build/compliance | Out-Null
iverilog -g2001 -Wall -s tb_compliance -o build/compliance/tb_compliance.vvp `
  rtl/riscv_pipe.v rtl/fetch.v rtl/decode.v rtl/execute.v `
  rtl/memory_stage.v rtl/writeback.v rtl/rv32m_divider.v tb/tb_compliance.v
vvp build/compliance/tb_compliance.vvp +sig_start=256 +sig_words=32
```

Replace `sig_start` and `sig_words` with the signature's **word index** and
word count in data memory. Obtain `begin_signature` and `end_signature` from
the ELF symbol table (`riscv64-unknown-elf-nm -n test.elf`): divide the start
byte address by four, and divide `(end - start)` by four. The bounds must fit
`DMEM_DEPTH`. Omit both plusargs when no signature dump is needed.

The harness runs until the core's existing `halted` output or a 1,000,000
cycle timeout. It waits five more clocks for in-flight writes to drain, then
writes:

- `build/compliance/status.txt`: `PASS`, `FAIL`,
  `HALTED_WITHOUT_RESULT`, or `TIMEOUT`
- `build/compliance/registers.hex`: x0 through x31, one word per line
- `build/compliance/signature.hex`: requested data-memory words, in ascending
  address order

The status markers are for the example termination macros above. If the
framework version uses a different halt convention, adapt its model macros
and status-register check consistently. A timeout or a halt without an
explicit result is not a pass.

For ModelSim, compile the same RTL and testbench with `tb_compliance` as the
top, set the working directory to the repository root, and run with the same
`+sig_start` / `+sig_words` plusargs.

## Compare and report

ACT4's generated tests are self-checking against results produced by its
configured Sail model. A `PASS` from the DUT's ACT4 test means the generated
check completed successfully; retain the test name, ELF, status, register
dump, and signature dump as evidence. A `FAIL` or timeout needs investigation.
For additional non-self-checking tests, run a reference model using the same
ISA/memory configuration and compare normalized signature words in order.
Do not compare raw ELF files or entire data-memory dumps.

Create a results table from the exact generated test list:

| Test | Result | Failure detail |
|---|---|---|
| (generated test name) | PASS / FAIL / TIMEOUT / NOT RUN | (PC, instruction, expected/actual, or reason) |

Report pass percentage as `passed / (passed + failed) * 100`. List excluded
or unsupported tests separately; do not silently include them as passes or
failures. Mark the percentage **not measured** until the complete selected
test list has actually run. This repository currently has no ACT4-generated
results, so it makes no compliance claim.

## Optional legacy riscv-tests

Build the upstream repository and submodules in its documented POSIX
environment. Select the `rv32ui` base-integer tests and `rv32um` multiply/
divide tests (the `-p` variants use the physical, no-virtual-memory test
environment). Use their test environment headers or equivalent macros to
halt through the same `EBREAK` marker convention. These tests are an extra
regression source; their signatures and boot/termination assumptions differ
from ACT4 and must be adapted per test environment.

