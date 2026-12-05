"""Compile and run the Mano computer with GHDL (VHDL-2008)."""
import argparse
import os
from pathlib import Path
import shutil
import subprocess
import sys
import tempfile

ROOT = Path(__file__).resolve().parent
SOURCES = ("mano_pkg.vhd", "register.vhd", "alu.vhd", "common_bus.vhd",
           "memory_unit.vhd", "control_unit.vhd", "cpu_top.vhd",
           "tests/tb_cpu.vhd", "sim/tb_program.vhd")
SCENARIOS = ("demo", "memory", "registers", "io", "interrupt", "wrap")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("image", nargs="?", type=Path,
                        help="run a hex image; omit to run the regression suite")
    parser.add_argument("--wave", type=Path, help="write a VCD trace for a hex image")
    parser.add_argument("--max-cycles", type=int, default=10000,
                        help="clock budget for a hex image (default: 10000)")
    args = parser.parse_args()
    if args.wave and not args.image:
        parser.error("--wave requires an image filename")
    if args.max_cycles < 1:
        parser.error("--max-cycles must be positive")
    if args.image and not args.image.is_file():
        parser.error(f"image does not exist: {args.image}")
    if args.wave and args.wave.resolve() == args.image.resolve():
        parser.error("waveform and program image need different filenames")

    ghdl = shutil.which(os.environ.get("GHDL", "ghdl"))
    if not ghdl:
        parser.error("GHDL was not found. Add it to PATH or set GHDL to the executable.")
    with tempfile.TemporaryDirectory() as build:
        def run(*arguments):
            subprocess.run([ghdl, *arguments], cwd=build, check=True)

        run("-a", "--std=08", *(str(ROOT / source) for source in SOURCES))
        if args.image:
            options = [f"-gimage_file={args.image.resolve()}", f"-gmax_cycles={args.max_cycles}"]
            if args.wave:
                options.append(f"--vcd={args.wave.resolve()}")
            run("--elab-run", "--std=08", "tb_program", *options, "--assert-level=error")
        else:
            run("-e", "--std=08", "tb_cpu")
            for scenario in SCENARIOS:
                run("-r", "--std=08", "tb_cpu", f"-gscenario={scenario}", "--assert-level=error")
            print(f"Passed all {len(SCENARIOS)} CPU scenarios.")


if __name__ == "__main__":
    try:
        main()
    except subprocess.CalledProcessError as error:
        sys.exit(error.returncode)
