# Morris Mano Basic Computer in VHDL

A runnable, instruction-level model of the 16-bit accumulator computer from M. Morris Mano's *Computer System Architecture*, Chapter 5. Load a short machine-code program, run it to `HLT`, and follow the program counter, accumulator, and memory bus in a waveform viewer.

**First lab:** add 3 and 5, store the result in memory, and watch the machine halt after 12 clock cycles.

## Run the first program

Install Python 3.8+ and GHDL with VHDL-2008 support. On Ubuntu, install them with `sudo apt install python3 ghdl`. On Windows, extract a standalone GHDL release and add its `bin` directory to `PATH`. Check the installation with `ghdl --version`. You can also set the environment variable `GHDL` to the absolute path of the executable. [GHDL installation guide](https://ghdl.github.io/ghdl/getting/index.html) · [Windows releases](https://github.com/ghdl/ghdl/releases)

From the repository root, run the following commands. Use `python3` on systems where that is the Python 3 command.

```sh
python simulate.py examples/add.hex
python simulate.py
```

The first command ends with the processor state below. The second runs six self-checking programs and prints `Passed all 6 CPU scenarios.` A failed assertion or an exhausted cycle budget returns a nonzero exit code.

```text
HLT  AC=0008  E='0'  PC=004  cycles=12
```

### Read the program

| Address (hex) | Word | Assembly | What changes |
| --- | --- | --- | --- |
| 000 | 2004 | LDA 004 | AC receives 0003 |
| 001 | 1005 | ADD 005 | AC becomes 0008 and E is clear |
| 002 | 3006 | STA 006 | RAM at 006 receives 0008 |
| 003 | 7001 | HLT | The CPU stops with PC pointing to 004 |
| 004 | 0003 | Data | First operand |
| 005 | 0005 | Data | Second operand |

To see the store, generate a waveform and open it in GTKWave or another VCD viewer:

```sh
python simulate.py examples/add.hex --wave add.vcd
gtkwave add.vcd
```

In the `tb_program.cpu` scope, add `clk`, `pc`, `ir`, `ac`, `address_i`, `write_enable`, `write_data`, and `halted`. Display the buses in hexadecimal. At the rising edge where `write_enable` is high, the address is `006` and the data is `0008`.

## Write your own program

Create a text file with one **four-digit hexadecimal word per line**, starting at address `000`. Use up to 4096 lines. Every omitted trailing address starts at zero. Keep comments, labels, blank lines, and address prefixes outside the image.

For a first experiment, copy [the addition program](examples/add.hex) to `my-program.hex`, change its last line from `0005` to `0009`, then run:

```sh
python simulate.py my-program.hex --max-cycles 1000
```

The accumulator should read `000C`. The default limit is 10,000 clock cycles. For peripheral input and interrupts, use the testbench as a template and drive the input pins from VHDL. [CPU testbench](tests/tb_cpu.vhd)

## Instruction reference

Words and addresses below are hexadecimal. AC is the 16-bit accumulator, PC is the 12-bit program counter, and E is the one-bit carry/link register. PC increments during fetch, so it already points at the following word during execution.

| Memory instruction | Direct | Indirect | Effect at effective address EA |
| --- | --- | --- | --- |
| AND | 0xxx | 8xxx | AC receives AC AND memory[EA] |
| ADD | 1xxx | 9xxx | Add memory[EA] to AC and copy the carry into E |
| LDA | 2xxx | Axxx | Load AC from memory[EA] |
| STA | 3xxx | Bxxx | Store AC at memory[EA] |
| BUN | 4xxx | Cxxx | Branch to EA |
| BSA | 5xxx | Dxxx | Save the return PC at EA and branch to EA + 1 |
| ISZ | 6xxx | Exxx | Increment memory[EA] and skip the next word if the result is zero |

In direct mode, `xxx` is EA. In indirect mode, the low 12 bits of memory[`xxx`] supply EA. For example, `C020` returns from a subroutine whose return address was saved at `020`.

| Register instructions | Effect |
| --- | --- |
| CLA `7800`, CLE `7400` | Clear AC or E |
| CMA `7200`, CME `7100` | Complement AC or E |
| CIR `7080`, CIL `7040` | Rotate the 17-bit E:AC pair right or left |
| INC `7020` | Increment AC modulo 65536, preserving E |
| SPA `7010`, SNA `7008` | Skip if the AC sign bit is clear or set, respectively |
| SZA `7004`, SZE `7002` | Skip if AC or E is zero |
| HLT `7001` | Stop fetching until reset |

| I/O instructions | Effect |
| --- | --- |
| INP `F800`, OUT `F400` | Copy the input byte into the low byte of AC, or send the low byte of AC to output |
| SKI `F200`, SKO `F100` | Skip if the input register is full or the output device is ready |
| ION `F080`, IOF `F040` | Enable or disable interrupts |

The decoder implements the 25 individual instructions above. Other register/I/O bit patterns act as no-ops. The controller uses three cycles for direct, register, and I/O instructions and four for indirect instructions. This timing is specific to this model. Use the book's timing tables for assignments that require its exact microoperations.

## Datapath and peripheral timing

The controller fetches a word from RAM at PC into IR, increments PC, then decodes the address into AR. An indirect instruction performs an extra RAM read before execution. Reads are combinational. Writes commit on the rising clock edge through a single multiplexer. The ALU updates AC and E when the instruction calls for it.

| Interface | Contract |
| --- | --- |
| `clk`, `reset` | Assert reset across a rising edge. Execution restarts at 000 with cleared registers and interrupts disabled. RAM retains writes across reset. |
| `input_data`, `input_strobe`, `input_full` | Pulse the strobe for one rising edge to latch a byte and set FGI. INP clears FGI and preserves AC's upper byte. Wait for `input_full = 0` before sending another byte to avoid overwriting unread input. |
| `output_data`, `output_strobe`, `output_done`, `output_ready` | Output starts ready. OUT presents a byte, pulses the strobe for one cycle, and clears FGO. Pulse `output_done` to set FGO again. |
| `pc_out`, `ac_out`, `e_out`, `halted` | Observe architectural state without reaching into internal signals. |

Peripheral signals are synchronous. If input arrives on the same edge as INP, AC receives the previous byte and the new byte stays pending. If output completion coincides with OUT, the ready flag is set.

With interrupts enabled, a pending input or ready output can request service at an instruction boundary. The CPU saves the next PC in RAM[000], disables interrupts, and fetches the handler at 001. ION takes effect after its own execution, which permits the usual `ION`, `BUN I 000` return sequence. A handler must service its device to avoid repeated requests. Reserve addresses 000 and 001 when writing interrupt-driven programs. The interrupt regression demonstrates the boot branch and vector.

## Source and verification

| Path | Responsibility |
| --- | --- |
| [cpu_top.vhd](cpu_top.vhd) | Datapath wiring, effective address, PC, I/O flags, interrupt entry |
| [control_unit.vhd](control_unit.vhd) | Fetch, decode, indirect, execute, interrupt-save, and halted states |
| [alu.vhd](alu.vhd) · [register.vhd](register.vhd) | Accumulator operations, carry/rotates, and loadable registers |
| [common_bus.vhd](common_bus.vhd) · [memory_unit.vhd](memory_unit.vhd) | RAM write-data selection and 4096 × 16-bit memory |
| [mano_pkg.vhd](mano_pkg.vhd) | Types and the default program image for standalone CPU instances |
| [sim/tb_program.vhd](sim/tb_program.vhd) | Hex loader, clock, reset, cycle budget, and final report |
| [tests/tb_cpu.vhd](tests/tb_cpu.vhd) | Six regression programs covering memory, indirect addressing, subroutine return, AC/E, skips, I/O, interrupt return, halt/reset, and address wraparound |

The testbenches target RTL simulation. FPGA deployment requires a board-specific wrapper, clock and pin constraints, and verification of the target device's RAM implementation. The design has been exercised in simulation; physical hardware operation is unverified.
