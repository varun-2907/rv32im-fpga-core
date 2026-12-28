#!/usr/bin/env python3
"""Build and run the project RTL regression suite."""
import shutil
import subprocess
import sys
from pathlib import Path


ROOT = Path(__file__).resolve().parent.parent # Repository root.
BUILD = ROOT / "build"                # Directory for compiled simulator executables.
CORE_SOURCES = [                      # Files shared by individual stage tests.
    "rtl/fetch.v", "rtl/decode.v", "rtl/execute.v", "rtl/memory_stage.v",
    "rtl/writeback.v", "rtl/rv32m_divider.v",
]
PIPELINE_SOURCES = ["rtl/riscv_pipe.v", *CORE_SOURCES] # RTL needed for pipeline tests.
TOP_SOURCES = ["rtl/riscv_top.v", "rtl/rv32im_fpga_top.v", "rtl/clock_control.v", *PIPELINE_SOURCES] # RTL needed for top-level tests.

TESTS = { # Testbench names mapped to their testbench and required source files.
    "decode": ("tb/tb_decode.v", CORE_SOURCES),
    "execute": ("tb/tb_execute.v", CORE_SOURCES),
    "memory": ("tb/tb_memory_stage.v", CORE_SOURCES),
    "fetch": ("tb/tb_fetch.v", CORE_SOURCES),
    "writeback": ("tb/tb_writeback.v", CORE_SOURCES),
    "pipeline_branch": ("tb/tb_pipe_branch.v", PIPELINE_SOURCES),
    "pipeline_hazard": ("tb/tb_pipe_hazard.v", PIPELINE_SOURCES),
    "pipeline_no_hazard": ("tb/tb_pipe_nohazard.v", PIPELINE_SOURCES),
    "pipeline_load": ("tb/tb_pipe_load.v", PIPELINE_SOURCES),
    "pipeline_control_misalign": ("tb/tb_pipe_control_misalign.v", PIPELINE_SOURCES),
    "pipeline_misalign": ("tb/tb_pipe_misalign.v", PIPELINE_SOURCES),
    "pipeline_halt": ("tb/tb_pipe_halt.v", PIPELINE_SOURCES),
    "pipeline_rv32im": ("tb/tb_pipe_rv32im.v", PIPELINE_SOURCES),
    "fpga_io": ("tb/tb_fpga_io.v", TOP_SOURCES),
    "single_cycle_smoke": ("tb/tb_riscv_top_smoke.v", TOP_SOURCES),
    "single_cycle": ("tb/tb_riscv_top.v", TOP_SOURCES),
    "single_cycle_rv32im": ("tb/tb_rv32im.v", TOP_SOURCES),
    "quick": ("tb/tb_quick.v", TOP_SOURCES),
    "single_cycle_loop": ("tb/tb_single_cycle_loop.v", TOP_SOURCES),
    "divider_edge": ("tb/tb_divider_edge.v", ["rtl/rv32m_divider.v"]),
    "pipeline_boundary": ("tb/tb_boundary.v", PIPELINE_SOURCES),
    "pipeline_reset": ("tb/tb_reset.v", PIPELINE_SOURCES),
    "execute_random": ("tb/tb_execute_random.v", CORE_SOURCES),
    "nested_loop": ("tb/tb_pipe_nested_loop.v", PIPELINE_SOURCES),
    "pipeline_matmul": ("tb/tb_pipe_matmul.v", PIPELINE_SOURCES),
    "pipeline_matmul_demo": ("tb/tb_pipe_matmul_demo.v", PIPELINE_SOURCES),
    "clock_control": ("tb/tb_clock_control.v", ["rtl/clock_control.v"]),
}


def resolve(tool): # Finds an executable on PATH or raises a clear setup error.
    path = shutil.which(tool)
    if not path:
        raise RuntimeError(f"Required tool not found on PATH: {tool}")
    return path


def main(): # Builds and runs every listed regression test.
    BUILD.mkdir(exist_ok=True) # Creates the output folder if it does not exist.
    for stale in BUILD.iterdir():
        if stale.is_file():
            stale.unlink()
    try:
        iverilog = resolve("iverilog")
        vvp = resolve("vvp")
    except RuntimeError as error:
        print(f"ERROR: {error}")
        return 2

    failures = []
    for name, (testbench, sources) in TESTS.items(): # Run each registered testbench.
        testbench_path = ROOT / testbench # Absolute path to this testbench.
        if not testbench_path.exists():
            failures.append((name, "missing testbench"))
            continue

        output = BUILD / f"{name}.vvp" # Compiled simulation executable for this test.
        compile_cmd = [
            iverilog, "-g2001", "-Wall", "-s", testbench_path.stem,
            "-o", str(output),
            *[str(ROOT / source) for source in sources],
            str(testbench_path),
        ]
        compiled = subprocess.run(
            compile_cmd, cwd=ROOT, capture_output=True, text=True
        )
        if compiled.returncode:
            failures.append((name, compiled.stderr or compiled.stdout))
            continue

        ran = subprocess.run(
            [vvp, str(output)], cwd=ROOT, capture_output=True, text=True
        )
        output_text = (ran.stdout + ran.stderr).strip()
        normalized_output = output_text.upper()
        failure_text = normalized_output.replace("RAN WITHOUT ERROR", "")
        reported_failure = any(
            marker in failure_text
            for marker in ("FAIL", "FATAL", "ERROR")
        )
        reported_pass = "PASS" in normalized_output or "RAN WITHOUT ERROR" in normalized_output
        passed = ran.returncode == 0 and reported_pass and not reported_failure
        print(f"{name}: {'PASS' if passed else 'FAIL'}")
        if not passed:
            failures.append((name, output_text))

    if failures:
        print("\nRegression failures:")
        for name, detail in failures:
            print(f"- {name}")
            if detail:
                print(detail)
        return 1

    print(f"\nAll {len(TESTS)} RTL testbenches passed.")
    return 0


if __name__ == "__main__":
    sys.exit(main())
