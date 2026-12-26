# Simulation Guide

Run all commands from the repository root (`systolic_array_int8/`).

## Compile (Verilog-2001)

```bash
iverilog -g2001 -Wall -o sim.out rtl/pe.v rtl/systolic_array.v rtl/systolic_top.v testbench/tb_systolic_top.v
```

### Optional: Test Parameterized `8×8` Array

```bash
iverilog -g2001 -Wall -Ptb_systolic_top.N=8 -o sim.out rtl/pe.v rtl/systolic_array.v rtl/systolic_top.v testbench/tb_systolic_top.v
```

## Run Simulation & Generate VCD Waveform

```bash
vvp sim.out
```

This executes 8 directed corner-case tests and 20 seeded randomized signed INT8 matrix tests (`28` total), prints cycle-count speedup vs. a sequential single-MAC baseline, and generates `waveforms/systolic_array.vcd`.

## Optional: Cross-Check with Python Golden Model

```bash
python3 simulation/golden_model.py
```

## Inspect Waveforms in GTKWave

```bash
gtkwave waveforms/systolic_array.vcd
```

1. In **SST**, expand `tb_systolic_top` → `u_dut`.
2. Add `clk`, `rst_n`, `start`, `busy`, `done`, `state`, `step`, and `compute_cycles` to **Signals**.
3. Expand `u_array` → `GEN_ROW[0].GEN_COL[0].u_pe` and add `a_in`, `b_in`, `acc_out`.
4. Also add `acc_out` from `GEN_ROW[0].GEN_COL[1].u_pe` and `GEN_ROW[3].GEN_COL[3].u_pe` to observe the diagonal wavefront delay across the mesh.
5. Set `a_in`, `b_in`, and `acc_out` to **Signed Decimal** and click **Zoom Fit**.
