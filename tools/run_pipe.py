#!/usr/bin/env python3
"""Prompt for a short RISC-V program and run it on the pipelined core."""
import subprocess
import sys
import os

import assemble  # assemble.py must be in the same folder

VERILOG_FILES = [ # RTL and testbench files needed for the interactive pipeline simulation.
    "rtl/riscv_pipe.v", "rtl/fetch.v", "rtl/decode.v", "rtl/execute.v",
    "rtl/memory_stage.v", "rtl/writeback.v", "rtl/rv32m_divider.v",
    "tb/tb_pipe_quick.v",
]

def main(): # Collects assembly, assembles it, compiles, simulates, and opens the waveform.
    root = os.path.dirname(os.path.dirname(os.path.abspath(__file__))) # Repository root.
    os.chdir(root)

    missing = [f for f in VERILOG_FILES if not os.path.exists(f)] # Files required before compilation.
    if missing:
        print(f"ERROR: missing required file(s) in this folder: {missing}")
        print("Check that the rtl/ and tb/ source files are present.")
        sys.exit(1)

    print("Type your RISC-V assembly below, one instruction per line.")
    print("(Use labels + beq for loops, e.g. 'loop:' then 'beq x1,x0,loop')")
    print("Type END on its own line when you're finished:\n")

    lines = [] # Assembly lines entered by the user.
    while True:
        try:
            line = input()
        except EOFError:
            break
        if line.strip() == "END":
            break
        lines.append(line)

    if not lines:
        print("No instructions entered -- nothing to do.")
        sys.exit(1)

    lines.append("ebreak")

    with open(os.path.join("asm", "quick_program.asm"), "w") as f:
        f.write("\n".join(lines) + "\n")

    print("\n----- ASSEMBLING -----")
    try:
        machine_code = assemble.assemble(lines)
    except Exception as e:
        print(f"ASSEMBLY ERROR: {e}")
        sys.exit(1)

    with open(os.path.join("mem", "quick_program.mem"), "w") as f:
        for line, instr in machine_code:
            f.write(f"{instr:08X}\n")
        for _ in range(max(0, 256 - len(machine_code))):
            f.write("00000013\n")

    for line, instr in machine_code:
        print(f"  {instr:08X}   {line}")
    print(f"-> wrote mem/quick_program.mem ({len(machine_code)} instructions)")

    print("\n----- COMPILING -----")
    compile_cmd = [
        "iverilog", "-g2001", "-s", "tb_pipe_quick",
        "-o", "quick_sim.vvp",
    ] + VERILOG_FILES
    result = subprocess.run(compile_cmd, capture_output=True, text=True)
    if result.returncode != 0:
        print("COMPILE FAILED:")
        print(result.stdout)
        print(result.stderr)
        sys.exit(1)
    print("Compile OK.")

    print("\n----- SIMULATING -----")
    try:
        result = subprocess.run(["vvp", "quick_sim.vvp"], capture_output=True,
                                 text=True, timeout=120)
    except subprocess.TimeoutExpired:
        print("SIMULATION HUNG (exceeded 120s) -- likely a combinational loop")
        print("or an infinite branch loop in your program. Stopping.")
        sys.exit(1)

    print(result.stdout)
    if result.stderr:
        print(result.stderr)

    if "SIMULATION_DONE" not in result.stdout:
        print("Simulation finished but didn't report SIMULATION_DONE --")
        print("check the output above for errors.")
        sys.exit(1)

    print("=" * 60)
    print("DONE. Opening waveform: quick_program.vcd")
    print("(close the GTKWave window when you're finished looking)")
    print("=" * 60)

    try:
        subprocess.run(["gtkwave", "quick_program.vcd"])
    except FileNotFoundError:
        print("Couldn't launch gtkwave automatically (not found on PATH).")
        print("Open it yourself with: gtkwave quick_program.vcd")
        input("Press Enter here once you're done looking at it...")
    except KeyboardInterrupt:
        print("\nStopped waiting for GTKWave. Simulation completed successfully.")
        print("Keeping asm/quick_program.asm, mem/quick_program.mem, and quick_program.vcd.")
        return

    print("\nWaveform closed.")
    answer = input("Flush this run's asm/quick_program.asm, mem/quick_program.mem, and .vcd before the next test? [y/n]: ").strip().lower()
    if answer == "y":
        for fname in (os.path.join("asm", "quick_program.asm"),
                      os.path.join("mem", "quick_program.mem"),
                      "quick_program.vcd"):
            if os.path.exists(fname):
                os.remove(fname)
        print("Flushed. Ready for a fresh run -- just run 'py tools/run_pipe.py' again.")
    else:
        print("Kept as-is. Note: running again will overwrite these same filenames.")

if __name__ == "__main__":
    main()
