// =============================================================================
// Testbench: tb_systolic_top
// Description: Self-checking testbench for the parameterized N x N signed INT8
//              output-stationary systolic array matrix multiplier.
//              Runs directed corner cases (basic, identity, zero, signed,
//              INT8 min/max extremes, back-to-back) plus 20 random matrix tests.
// Standard:    Verilog-2001 (Icarus Verilog compatible)
// =============================================================================

`timescale 1ns/1ps

module tb_systolic_top;

    parameter N      = 4;
    parameter DATA_W = 8;
    parameter ACC_W  = 32;
    parameter CLK_P  = 10; // 100 MHz clock

    reg                         clk;
    reg                         rst_n;
    reg                         start;
    reg  [N*N*DATA_W-1:0]       mat_a_flat;
    reg  [N*N*DATA_W-1:0]       mat_b_flat;
    wire [N*N*ACC_W-1:0]        mat_c_flat;
    wire                        busy;
    wire                        done;
    wire [15:0]                 compute_cycles;

    // Testbench 2D shadow arrays for readability and golden calculation
    reg signed [DATA_W-1:0] A [0:N-1][0:N-1];
    reg signed [DATA_W-1:0] B [0:N-1][0:N-1];
    reg signed [ACC_W-1:0]  expected_C [0:N-1][0:N-1];

    integer pass_count;
    integer fail_count;
    integer total_tests;
    integer total_cycles_accum;
    integer seed;
    integer t;

    // Instantiate DUT
    systolic_top #(
        .N     (N),
        .DATA_W(DATA_W),
        .ACC_W (ACC_W)
    ) u_dut (
        .clk           (clk),
        .rst_n         (rst_n),
        .start         (start),
        .mat_a_flat    (mat_a_flat),
        .mat_b_flat    (mat_b_flat),
        .mat_c_flat    (mat_c_flat),
        .busy          (busy),
        .done          (done),
        .compute_cycles(compute_cycles)
    );

    // Clock generation
    initial clk = 1'b0;
    always #(CLK_P/2) clk = ~clk;

    // Waveform dump for GTKWave
    initial begin
        $dumpfile("waveforms/systolic_array.vcd");
        $dumpvars(0, tb_systolic_top);
    end

    // Task: Pack 2D matrices A, B, compute golden expected_C, run DUT, verify
    task run_and_check;
        input [8*32-1:0] test_name;
        input integer    verbose;
        integer r, c, k;
        integer err_this_test;
        reg signed [ACC_W-1:0] got_val;
        reg signed [ACC_W-1:0] sum;
        integer timeout;
        begin
            total_tests   = total_tests + 1;
            err_this_test = 0;

            // Pack A and B into flattened vectors and compute golden result
            for (r = 0; r < N; r = r + 1) begin
                for (c = 0; c < N; c = c + 1) begin
                    mat_a_flat[(r*N + c)*DATA_W +: DATA_W] = A[r][c];
                    mat_b_flat[(r*N + c)*DATA_W +: DATA_W] = B[r][c];
                    sum = {ACC_W{1'b0}};
                    for (k = 0; k < N; k = k + 1) begin
                        sum = sum + (A[r][k] * B[k][c]);
                    end
                    expected_C[r][c] = sum;
                end
            end

            // Pulse start cleanly on negedge
            @(negedge clk);
            start = 1'b1;
            @(negedge clk);
            start = 1'b0;

            // Wait for done with timeout guard
            timeout = 0;
            while (!done && timeout < 100) begin
                @(posedge clk);
                timeout = timeout + 1;
            end

            if (!done) begin
                $display("[FAIL] %0s : TIMEOUT waiting for done!", test_name);
                fail_count = fail_count + 1;
                disable run_and_check;
            end

            total_cycles_accum = total_cycles_accum + compute_cycles;

            // Verify every output element
            for (r = 0; r < N; r = r + 1) begin
                for (c = 0; c < N; c = c + 1) begin
                    got_val = mat_c_flat[(r*N + c)*ACC_W +: ACC_W];
                    if (got_val !== expected_C[r][c]) begin
                        $display("  MISMATCH C[%0d][%0d]: got=%0d expected=%0d",
                                 r, c, got_val, expected_C[r][c]);
                        err_this_test = err_this_test + 1;
                    end
                end
            end

            if (verbose) begin
                $display("------------------------------------------------------------");
                $display("Test: %0s (compute_cycles = %0d)", test_name, compute_cycles);
                $display("Matrix A:");
                for (r = 0; r < N; r = r + 1) begin
                    $write("  [ ");
                    for (c = 0; c < N; c = c + 1) $write("%5d ", A[r][c]);
                    $display("]");
                end
                $display("Matrix B:");
                for (r = 0; r < N; r = r + 1) begin
                    $write("  [ ");
                    for (c = 0; c < N; c = c + 1) $write("%5d ", B[r][c]);
                    $display("]");
                end
                $display("Matrix C = A x B (Hardware Output):");
                for (r = 0; r < N; r = r + 1) begin
                    $write("  [ ");
                    for (c = 0; c < N; c = c + 1) begin
                        got_val = mat_c_flat[(r*N + c)*ACC_W +: ACC_W];
                        $write("%8d ", got_val);
                    end
                    $display("]");
                end
            end

            if (err_this_test == 0) begin
                pass_count = pass_count + 1;
                $display("[PASS] %0s (cycles=%0d)", test_name, compute_cycles);
            end else begin
                fail_count = fail_count + 1;
                $display("[FAIL] %0s (%0d mismatches)", test_name, err_this_test);
            end

            // Return to IDLE cleanly
            @(posedge clk);
        end
    endtask

    // Helper: fill matrix with zeros
    task clear_matrices;
        integer r, c;
        begin
            for (r = 0; r < N; r = r + 1)
                for (c = 0; c < N; c = c + 1) begin
                    A[r][c] = 0;
                    B[r][c] = 0;
                end
        end
    endtask

    // Main test sequence
    integer r, c;
    integer seq_mac_cycles;
    initial begin
        rst_n              = 1'b0;
        start              = 1'b0;
        mat_a_flat         = {(N*N*DATA_W){1'b0}};
        mat_b_flat         = {(N*N*DATA_W){1'b0}};
        pass_count         = 0;
        fail_count         = 0;
        total_tests        = 0;
        total_cycles_accum = 0;
        seed               = 32'h20261226;

        $display("============================================================");
        $display("  %0dx%0d Signed INT8 Systolic Array Verification (iverilog)", N, N);
        $display("============================================================");

        // Hold reset for 3 cycles
        repeat (3) @(negedge clk);
        rst_n = 1'b1;
        repeat (2) @(negedge clk);

        // ---------------------------------------------------------------------
        // Test 1: Basic positive integers (easy to hand-verify in viva)
        // ---------------------------------------------------------------------
        for (r = 0; r < N; r = r + 1) begin
            for (c = 0; c < N; c = c + 1) begin
                A[r][c] = r*N + c + 1;
                B[r][c] = (r == c) ? 2 : 1;
            end
        end
        run_and_check("Test 1: Basic Positive", 1);

        // ---------------------------------------------------------------------
        // Test 2: Identity matrix (A * I = A)
        // ---------------------------------------------------------------------
        for (r = 0; r < N; r = r + 1) begin
            for (c = 0; c < N; c = c + 1) begin
                A[r][c] = (r*N + c) * 3 - 20;
                B[r][c] = (r == c) ? 8'sd1 : 8'sd0;
            end
        end
        run_and_check("Test 2: Identity (A*I=A)", 0);

        // ---------------------------------------------------------------------
        // Test 3: Zero matrix (A * 0 = 0)
        // ---------------------------------------------------------------------
        for (r = 0; r < N; r = r + 1) begin
            for (c = 0; c < N; c = c + 1) begin
                A[r][c] = -15 + r*7 + c*3;
                B[r][c] = 8'sd0;
            end
        end
        run_and_check("Test 3: Zero Matrix", 0);

        // ---------------------------------------------------------------------
        // Test 4: Signed mixed values (checks two's complement MAC)
        // ---------------------------------------------------------------------
        for (r = 0; r < N; r = r + 1) begin
            for (c = 0; c < N; c = c + 1) begin
                A[r][c] = ((r + c) % 2 == 0) ? (r*5 + c + 2) : -(r*4 + c + 3);
                B[r][c] = ((r * c) % 2 == 0) ? -(c*6 + r + 1) : (r*3 + c + 4);
            end
        end
        run_and_check("Test 4: Mixed Signed", 1);

        // ---------------------------------------------------------------------
        // Test 5: Extreme INT8 min (-128) * min (-128) corner case
        // ---------------------------------------------------------------------
        for (r = 0; r < N; r = r + 1) begin
            for (c = 0; c < N; c = c + 1) begin
                A[r][c] = -8'sd128;
                B[r][c] = -8'sd128;
            end
        end
        run_and_check("Test 5: Extreme (-128)*(-128)", 0);

        // ---------------------------------------------------------------------
        // Test 6: Extreme INT8 min (-128) * max (+127) corner case
        // ---------------------------------------------------------------------
        for (r = 0; r < N; r = r + 1) begin
            for (c = 0; c < N; c = c + 1) begin
                A[r][c] = -8'sd128;
                B[r][c] =  8'sd127;
            end
        end
        run_and_check("Test 6: Extreme (-128)*(+127)", 0);

        // ---------------------------------------------------------------------
        // Test 7: Back-to-back without reset (verifies internal clear_acc)
        // ---------------------------------------------------------------------
        for (r = 0; r < N; r = r + 1) begin
            for (c = 0; c < N; c = c + 1) begin
                A[r][c] = 8'sd127;
                B[r][c] = 8'sd127;
            end
        end
        run_and_check("Test 7a: Back-to-Back (+127)", 0);

        for (r = 0; r < N; r = r + 1) begin
            for (c = 0; c < N; c = c + 1) begin
                A[r][c] = (r == c) ? 8'sd1 : 8'sd0;
                B[r][c] = (r == c) ? 8'sd1 : 8'sd0;
            end
        end
        run_and_check("Test 7b: Back-to-Back (I*I)", 0);

        // ---------------------------------------------------------------------
        // Tests 8..27: 20 Randomized Signed INT8 Matrix Multiplications
        // ---------------------------------------------------------------------
        for (t = 1; t <= 20; t = t + 1) begin
            for (r = 0; r < N; r = r + 1) begin
                for (c = 0; c < N; c = c + 1) begin
                    // Range [-128, 127]
                    A[r][c] = $random(seed);
                    B[r][c] = $random(seed);
                end
            end
            run_and_check("Random Signed INT8 Test", 0);
        end

        // ---------------------------------------------------------------------
        // Final Summary & Cycle Comparison
        // ---------------------------------------------------------------------
        seq_mac_cycles = N * N * N;
        $display("============================================================");
        $display("  SUMMARY: %0d / %0d PASSED, %0d FAILED",
                 pass_count, total_tests, fail_count);
        $display("  Systolic Active Compute Cycles : %0d cycles", 3*N - 2);
        $display("  Sequential 1-MAC Baseline      : %0d cycles (N^3)", seq_mac_cycles);
        $display("  Compute Speedup                : %0.2fx",
                 (seq_mac_cycles * 1.0) / (3*N - 2));
        $display("  Waveform saved to              : waveforms/systolic_array.vcd");
        $display("============================================================");

        if (fail_count != 0)
            $fatal(1, "Simulation failed with %0d failing tests.", fail_count);

        $finish;
    end

endmodule
