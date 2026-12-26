#!/usr/bin/env python3
"""
Golden Reference Model for 4x4 Signed INT8 Systolic Array.
Computes Test 1 and Test 4 from tb_systolic_top.v in software so you can
cross-verify your Verilog hardware outputs against Python (no NumPy required).
"""

def matmul_int8(A, B):
    N = len(A)
    C = [[0 for _ in range(N)] for _ in range(N)]
    for r in range(N):
        for c in range(N):
            acc = 0
            for k in range(N):
                acc += int(A[r][k]) * int(B[k][c])
            C[r][c] = acc
    return C

def print_matrix(name, M):
    print(f"{name}:")
    for row in M:
        print("  [ " + " ".join(f"{val:6d}" for val in row) + " ]")

def main():
    N = 4

    # Matches Test 1 in tb/tb_systolic_top.v
    A1 = [[r * N + c + 1 for c in range(N)] for r in range(N)]
    B1 = [[2 if r == c else 1 for c in range(N)] for r in range(N)]
    C1 = matmul_int8(A1, B1)

    print("=== Golden Model: Test 1 (Basic Positive) ===")
    print_matrix("A", A1)
    print_matrix("B", B1)
    print_matrix("C = A x B", C1)
    print()

    # Matches Test 4 in tb/tb_systolic_top.v
    A4 = [[(r * 5 + c + 2) if (r + c) % 2 == 0 else -(r * 4 + c + 3)
           for c in range(N)] for r in range(N)]
    B4 = [[-(c * 6 + r + 1) if (r * c) % 2 == 0 else (r * 3 + c + 4)
           for c in range(N)] for r in range(N)]
    C4 = matmul_int8(A4, B4)

    print("=== Golden Model: Test 4 (Mixed Signed) ===")
    print_matrix("A", A4)
    print_matrix("B", B4)
    print_matrix("C = A x B", C4)
    print()

    # Cycle comparison table for viva/report
    print("=== Scaling Comparison: Systolic Array vs. Single Sequential MAC ===")
    print(f"{'Size (NxN)':<12} {'PEs':<8} {'Systolic (3N-2)':<18} {'Single MAC (N^3)':<18} {'Speedup':<10}")
    for size in [4, 8, 16, 32]:
        sys_cyc = 3 * size - 2
        seq_cyc = size ** 3
        print(f"{f'{size}x{size}':<12} {size*size:<8} {sys_cyc:<18} {seq_cyc:<18} {seq_cyc/sys_cyc:.2f}x")

if __name__ == "__main__":
    main()
