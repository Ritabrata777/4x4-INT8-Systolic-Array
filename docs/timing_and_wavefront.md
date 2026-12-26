# Timing, Wavefront Schedule & Scaling

## 1. Why Input Skewing Is Required

Every `PE(r, c)` computes:

$$C[r][c] = \sum_{k=0}^{N-1} A[r][k] \cdot B[k][c]$$

Because each PE registers `a_in → a_out` and `b_in → b_out` for **1 clock cycle**:
- An element injected at row `r`'s left edge (`PE(r, 0)`) reaches `PE(r, c)` **`c` cycles later**.
- An element injected at col `c`'s top edge (`PE(0, c)`) reaches `PE(r, c)` **`r` cycles later**.

To make `A[r][k]` and `B[k][c]` meet at `PE(r, c)` on the exact same rising clock edge:
- Inject `A[r][k]` at `step = k + r` → arrives at `(r, c)` at `step = k + r + c`.
- Inject `B[k][c]` at `step = k + c` → arrives at `(r, c)` at `step = k + r + c`.
- When `step - r` (or `step - c`) is outside `[0, N-1]`, inject `0` so accumulators remain uncorrupted.

---

## 2. Input Injection Schedule (4×4 Example, `TOTAL_STEPS = 10`)

| `step` | Row 0 (`a_in[0]`) | Row 1 (`a_in[1]`) | Row 2 (`a_in[2]`) | Row 3 (`a_in[3]`) | Col 0 (`b_in[0]`) | Col 1 (`b_in[1]`) | Col 2 (`b_in[2]`) | Col 3 (`b_in[3]`) |
|:---:|:---:|:---:|:---:|:---:|:---:|:---:|:---:|:---:|
| `0` | `A[0][0]` | `0` | `0` | `0` | `B[0][0]` | `0` | `0` | `0` |
| `1` | `A[0][1]` | `A[1][0]` | `0` | `0` | `B[1][0]` | `B[0][1]` | `0` | `0` |
| `2` | `A[0][2]` | `A[1][1]` | `A[2][0]` | `0` | `B[2][0]` | `B[1][1]` | `B[0][2]` | `0` |
| `3` | `A[0][3]` | `A[1][2]` | `A[2][1]` | `A[3][0]` | `B[3][0]` | `B[2][1]` | `B[1][2]` | `B[0][3]` |
| `4` | `0` | `A[1][3]` | `A[2][2]` | `A[3][1]` | `0` | `B[3][1]` | `B[2][2]` | `B[1][3]` |
| `5` | `0` | `0` | `A[2][3]` | `A[3][2]` | `0` | `0` | `B[3][2]` | `B[2][3]` |
| `6` | `0` | `0` | `0` | `A[3][3]` | `0` | `0` | `0` | `B[3][3]` |
| `7` | `0` | `0` | `0` | `0` | `0` | `0` | `0` | `0` |
| `8` | `0` | `0` | `0` | `0` | `0` | `0` | `0` | `0` |
| `9` | `0` | `0` | `0` | `0` | `0` | `0` | `0` | `0` |

* `PE(0, 0)` finishes at the end of `step = 3`.
* `PE(3, 3)` receives `A[3][3]` and `B[3][3]` and finishes at the end of `step = 9` (total `3×4 - 2 = 10` compute cycles).

---

## 3. Flattened Vector Packing (Row-Major)

| Signal | Slice Formula | Meaning |
|---|---|---|
| `mat_a_flat` | `[(r*N + k)*DATA_W +: DATA_W]` | `A[r][k]` (signed `INT8`) |
| `mat_b_flat` | `[(k*N + c)*DATA_W +: DATA_W]` | `B[k][c]` (signed `INT8`) |
| `mat_c_flat` | `[(r*N + c)*ACC_W +: ACC_W]` | `C[r][c]` (signed `INT32`) |

---

## 4. Scaling Comparison vs. Sequential Single-MAC Baseline

| Array Size (`N×N`) | PEs (`N²`) | Systolic Active Cycles (`3N - 2`) | Single MAC (`N³`) | Speedup |
|---:|---:|---:|---:|---:|
| `4×4` | `16` | `10` | `64` | **`6.40×`** |
| `8×8` | `64` | `22` | `512` | **`23.27×`** |
| `16×16` | `256` | `46` | `4096` | **`89.04×`** |
| `32×32` | `1024` | `94` | `32768` | **`348.60×`** |

Run `python3 simulation/golden_model.py` to regenerate this table and cross-verify the `4×4` directed test outputs.
