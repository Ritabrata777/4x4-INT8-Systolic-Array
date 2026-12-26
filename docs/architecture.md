# Architecture Overview

## 1. Design Philosophy

This project implements a parameterized **N×N Output-Stationary Signed INT8 Systolic Array** in **IEEE 1364-2001 (Verilog-2001)**, fully compatible with **Icarus Verilog (`iverilog`)** and **GTKWave** without requiring any physical FPGA board.

In an **output-stationary** dataflow (used in modern AI accelerators and Tensor Cores):
- Matrix **A** rows stream **left-to-right** across the array.
- Matrix **B** columns stream **top-to-bottom** down the array.
- Each partial sum `C[r][c]` stays **stationary inside `PE(r, c)`** until all `N` multiply-accumulate (MAC) operations complete.

---

## 2. Module Hierarchy

```text
systolic_top (rtl/systolic_top.v)
 ├── Control FSM (ST_IDLE -> ST_CLEAR -> ST_COMPUTE -> ST_DONE)
 ├── Input Skewing Network (continuous assign generate loop)
 └── u_array: systolic_array (rtl/systolic_array.v)
      └── N x N instances of u_pe: pe (rtl/pe.v)
```

### Processing Element (`rtl/pe.v`)
- Inputs: `clk`, `rst_n`, `en`, `clear_acc`, signed `a_in[DATA_W-1:0]`, signed `b_in[DATA_W-1:0]`
- Outputs: registered signed `a_out[DATA_W-1:0]`, registered signed `b_out[DATA_W-1:0]`, registered signed `acc_out[ACC_W-1:0]`
- Arithmetic:
  - `prod = a_in * b_in` (signed `INT8 × INT8` → signed `INT16`, range `-16,256` to `+16,384`)
  - Sign-extended automatically to signed `INT32` (`acc_out`) to prevent overflow even for large matrix sizes (up to `N = 65,536`).
- `clear_acc` resets both pipeline registers (`a_out`, `b_out`) and `acc_out` synchronously, allowing back-to-back matrix multiplications without toggling global `rst_n`.

### Array Mesh (`rtl/systolic_array.v`)
- Uses nested Verilog-2001 `generate` loops (`GEN_ROW`, `GEN_COL`) to instantiate `N × N` PEs.
- Internal horizontal and vertical buses:
  - `a_bus[r][c]` connects `PE(r, c-1).a_out` to `PE(r, c).a_in`
  - `b_bus[r][c]` connects `PE(r-1, c).b_out` to `PE(r, c).b_in`
- Flattened packed ports (`a_in_flat`, `b_in_flat`, `c_out_flat`) keep the interface strictly Verilog-2001 compliant.

### Top-Level Wrapper (`rtl/systolic_top.v`)
- Latches `mat_a_flat` and `mat_b_flat` into internal registers `a_reg` and `b_reg` when `start` is pulsed in `ST_IDLE`.
- Drives the `N` left-edge and `N` top-edge inputs using continuous `assign` skewing logic to avoid sensitivity-list glitches in `iverilog`.
- Tracks exact active compute cycles on `compute_cycles` (`3N - 2`).

---

## 3. Block Diagram

```text
                B[k][0]    B[k][1]    B[k][2]    B[k][3]
                   │          │          │          │
                   ▼          ▼          ▼          ▼
  A[0][k] ──► [ PE 0,0 ]►[ PE 0,1 ]►[ PE 0,2 ]►[ PE 0,3 ]
                   │          │          │          │
                   ▼          ▼          ▼          ▼
  A[1][k] ──► [ PE 1,0 ]►[ PE 1,1 ]►[ PE 1,2 ]►[ PE 1,3 ]
                   │          │          │          │
                   ▼          ▼          ▼          ▼
  A[2][k] ──► [ PE 2,0 ]►[ PE 2,1 ]►[ PE 2,2 ]►[ PE 2,3 ]
                   │          │          │          │
                   ▼          ▼          ▼          ▼
  A[3][k] ──► [ PE 3,0 ]►[ PE 3,1 ]►[ PE 3,2 ]►[ PE 3,3 ]
```

---

## 4. Control FSM States

| State | Encoding | Action | Next State |
|---|:---:|---|---|
| `ST_IDLE` | `2'd0` | Clears `done`, holds `mat_c_flat`. On `start`, latches `A`/`B`, asserts `busy`. | `ST_CLEAR` (if `start`) |
| `ST_CLEAR` | `2'd1` | Asserts `pe_clear` for 1 cycle to zero all PE registers and accumulators. | `ST_COMPUTE` |
| `ST_COMPUTE` | `2'd2` | Asserts `pe_en`, streams skewed `A`/`B` wavefronts for `step = 0 .. 3N-3`, increments `compute_cycles`. | `ST_DONE` (at last step) |
| `ST_DONE` | `2'd3` | Deasserts `busy`, asserts `done` (`mat_c_flat` holds final `C = A × B`). | `ST_IDLE` |

---

## 5. Possible Extensions

- **Post-Processing Unit:** Add ReLU activation and INT32→INT8 requantization on `mat_c_flat`.
- **Bus Wrapper:** Wrap `systolic_top` with an **AXI4-Lite** or **APB** slave register interface.
- **Dataflow Comparison:** Build a weight-stationary variant and compare register count and latency.
- **Open-Source Synthesis:** Run through **Yosys** or **AMD Vivado** to report LUT, FF, DSP usage, and `Fmax`.
