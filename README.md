# 4×4 Signed INT8 Systolic Array (Verilog-2001)

![HDL](https://img.shields.io/badge/HDL-Verilog--2001-blue)
![Architecture](https://img.shields.io/badge/Dataflow-Output--Stationary-informational)
![Precision](https://img.shields.io/badge/Precision-INT8%20%E2%86%92%20INT32-green)
![Simulator](https://img.shields.io/badge/Tools-Icarus%20Verilog%20%7C%20GTKWave-green)

---

## 1. Project Overview

A clean, synthesizable, FPGA-independent **parameterized N×N Signed INT8 Output-Stationary Systolic Array** matrix multiplier written in **IEEE 1364-2001 (Verilog-2001)**. It computes `C = A × B` using a mesh of signed multiply-accumulate (MAC) Processing Elements (`INT8 × INT8 → INT32`), controlled by a built-in FSM and continuous-assign input skewing network.

A self-checking testbench (`testbench/tb_systolic_top.v`) verifies 8 directed corner cases (positive, identity, zero, signed mixed, INT8 min/max extremes, back-to-back runs) alongside 20 seeded randomized signed INT8 matrix multiplications (`28` total tests) and reports speedup against a sequential single-MAC baseline.

---

## 2. Features

- **Output-Stationary N×N Mesh:** Matrix `A` streams left-to-right, Matrix `B` streams top-to-bottom, and partial sums remain stationary inside each PE.
- **Fully Parameterized:** Override `N`, `DATA_W`, or `ACC_W` directly at compile time (verified for both **4×4** and **8×8**).
- **Signed INT8 → INT32 Arithmetic:** Supports `-128` to `+127` inputs with 32-bit signed accumulation (zero overflow up to `N = 65,536`).
- **Built-in Control FSM & Skewing:** Latch inputs on `start`, clear PE accumulators cleanly between back-to-back runs without global reset, and assert `done` after `3N - 2` compute cycles.
- **Self-Checking Testbench:** 28 automated tests (directed + randomized) using `!==` golden comparison, plus VCD dump to `waveforms/systolic_array.vcd`.

---

## 3. Block Diagram

```mermaid
flowchart LR
    A(["mat_a_flat<br/>(N×N INT8)"]) --> TOP["systolic_top<br/>(FSM + Input Skew)"]
    B(["mat_b_flat<br/>(N×N INT8)"]) --> TOP
    START(["start / rst_n"]) --> TOP

    TOP -->|"skewed rows & cols"| ARR["systolic_array<br/>(N×N PE Mesh)"]
    ARR --> C(["mat_c_flat<br/>(N×N INT32)"])
    TOP --> STATUS(["busy / done / compute_cycles"])
```

---

## 4. Wavefront Timing Summary

| Array Size (`N×N`) | PEs (`N²`) | Active Compute Cycles (`3N - 2`) | Sequential 1-MAC (`N³`) | Speedup |
|:---:|:---:|:---:|:---:|:---:|
| `4×4` (default) | `16` | `10` | `64` | **`6.40×`** |
| `8×8` | `64` | `22` | `512` | **`23.27×`** |
| `16×16` | `256` | `46` | `4096` | **`89.04×`** |
| `32×32` | `1024` | `94` | `32768` | **`348.60×`** |

See [docs/timing_and_wavefront.md](docs/timing_and_wavefront.md) and [docs/architecture.md](docs/architecture.md) for the exact cycle-by-cycle injection schedule, FSM states, and module details.

---

## 5. Port Descriptions (`systolic_top`)

| Port | Direction | Width | Description |
|---|---|---|---|
| `clk` | Input | `1` | System clock |
| `rst_n` | Input | `1` | Active-low asynchronous reset |
| `start` | Input | `1` | Single-cycle pulse to latch inputs and start multiplication |
| `mat_a_flat` | Input | `N·N·DATA_W` | Flattened row-major signed Matrix `A` (`INT8`) |
| `mat_b_flat` | Input | `N·N·DATA_W` | Flattened row-major signed Matrix `B` (`INT8`) |
| `mat_c_flat` | Output | `N·N·ACC_W` | Flattened row-major signed Matrix `C = A × B` (`INT32`) |
| `busy` | Output | `1` | High while clearing/computing |
| `done` | Output | `1` | Single-cycle pulse when `mat_c_flat` is ready |
| `compute_cycles` | Output | `16` | Active compute cycle count (`3N - 2`) |

---

## 6. Repository Structure

```text
systolic_array_int8/
├── rtl/
│   ├── pe.v                      # Signed INT8×INT8 → INT32 MAC Processing Element
│   ├── systolic_array.v          # Parameterized N×N PE mesh (generate loops)
│   └── systolic_top.v            # Control FSM + input skewing network + array wrapper
├── testbench/
│   └── tb_systolic_top.v         # Self-checking testbench (8 directed + 20 random)
├── simulation/
│   ├── README.md                 # Compile, run, and GTKWave commands
│   └── golden_model.py           # Optional Python golden reference & scaling script
├── docs/
│   ├── architecture.md           # Hierarchy, dataflow, and FSM documentation
│   └── timing_and_wavefront.md   # Cycle-by-cycle skew schedule & scaling table
├── waveforms/
│   └── .gitkeep                  # Generated .vcd waveforms saved here (gitignored)
├── .gitignore
└── README.md
```

---

## 7. Quick Start (Icarus Verilog + GTKWave)

From the repository root (`systolic_array_int8/`):

```bash
iverilog -g2001 -Wall -o sim.out rtl/pe.v rtl/systolic_array.v rtl/systolic_top.v testbench/tb_systolic_top.v
vvp sim.out
gtkwave waveforms/systolic_array.vcd
```

See [simulation/README.md](simulation/README.md) for the `8×8` parameter override command, Python cross-check, and recommended GTKWave signals.

---

## 8. Viva / Interview Notes

1. **Why output-stationary?** Partial sums stay inside each PE's local accumulator register, avoiding repeated partial-sum bus switching during accumulation.
2. **Why INT32 accumulators for INT8 inputs?** `INT8 × INT8` produces up to 16 bits signed (`-16,256` to `+16,384`); 32-bit accumulation prevents overflow up to `N = 65,536` and matches industry Tensor Core / NPU conventions.
3. **What is the total latency vs. compute cycles?** `3N - 2` active compute cycles (`10` for `4×4`) plus `1` `ST_CLEAR` cycle and `1` `ST_DONE` cycle (`12` cycles handshake-to-done).
