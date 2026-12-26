// =============================================================================
// Module: systolic_top
// Description: Top-level controller + input-skew feeder + N x N systolic array.
//              Accepts full matrices A and B (row-major packed vectors), latches
//              them on start, clears PE accumulators, streams skewed wavefronts
//              for (3*N - 2) compute cycles, and asserts done with C = A * B.
//
// Wavefront Timing (for N x N output-stationary array):
//   PE(r, c) needs A[r][k] and B[k][c] on the same clock cycle.
//   Inject A[r][k] at step = k + r  -> arrives at PE(r, c) at step = k + r + c
//   Inject B[k][c] at step = k + c  -> arrives at PE(r, c) at step = k + r + c
//   Last product A[N-1][N-1]*B[N-1][N-1] completes at step = 3*N - 3.
//   For N = 4: 3*4 - 2 = 10 compute cycles (vs. 64 cycles for 1 sequential MAC).
//
// Flattened Port Mapping (row-major):
//   mat_a_flat[(r*N + k)*DATA_W +: DATA_W]  -> A[r][k] (signed INT8)
//   mat_b_flat[(k*N + c)*DATA_W +: DATA_W]  -> B[k][c] (signed INT8)
//   mat_c_flat[(r*N + c)*ACC_W  +: ACC_W]   -> C[r][c] (signed INT32)
//
// Standard:    Verilog-2001 (Icarus Verilog compatible)
// =============================================================================

`timescale 1ns/1ps

module systolic_top #(
    parameter N      = 4,
    parameter DATA_W = 8,
    parameter ACC_W  = 32
)(
    input  wire                     clk,
    input  wire                     rst_n,
    input  wire                     start,
    input  wire [N*N*DATA_W-1:0]    mat_a_flat,
    input  wire [N*N*DATA_W-1:0]    mat_b_flat,
    output wire [N*N*ACC_W-1:0]     mat_c_flat,
    output reg                      busy,
    output reg                      done,
    output reg  [15:0]              compute_cycles
);

    // Total active compute cycles for output-stationary wavefront
    localparam TOTAL_STEPS = 3*N - 2;
    localparam COUNT_W     = 16;

    // FSM states
    localparam [1:0] ST_IDLE    = 2'd0;
    localparam [1:0] ST_CLEAR   = 2'd1;
    localparam [1:0] ST_COMPUTE = 2'd2;
    localparam [1:0] ST_DONE    = 2'd3;

    reg [1:0]               state;
    reg [COUNT_W-1:0]       step;
    reg [N*N*DATA_W-1:0]    a_reg;
    reg [N*N*DATA_W-1:0]    b_reg;

    wire                    pe_en;
    wire                    pe_clear;
    wire [N*DATA_W-1:0]     a_in_skewed;
    wire [N*DATA_W-1:0]     b_in_skewed;

    assign pe_clear = (state == ST_CLEAR);
    assign pe_en    = (state == ST_COMPUTE);

    // -------------------------------------------------------------------------
    // Input Skewing Network (continuous assign, zero sensitivity glitches)
    // -------------------------------------------------------------------------
    genvar idx;
    generate
        for (idx = 0; idx < N; idx = idx + 1) begin : GEN_SKEW
            wire                a_valid;
            wire                b_valid;
            wire [COUNT_W-1:0]  a_k;
            wire [COUNT_W-1:0]  b_k;

            // Row idx receives A[idx][step - idx] when 0 <= (step - idx) < N
            assign a_valid = (state == ST_COMPUTE) && (step >= idx) && (step < (idx + N));
            assign a_k     = a_valid ? (step - idx) : {COUNT_W{1'b0}};
            assign a_in_skewed[idx*DATA_W +: DATA_W] =
                a_valid ? a_reg[(idx*N + a_k)*DATA_W +: DATA_W] : {DATA_W{1'b0}};

            // Col idx receives B[step - idx][idx] when 0 <= (step - idx) < N
            assign b_valid = (state == ST_COMPUTE) && (step >= idx) && (step < (idx + N));
            assign b_k     = b_valid ? (step - idx) : {COUNT_W{1'b0}};
            assign b_in_skewed[idx*DATA_W +: DATA_W] =
                b_valid ? b_reg[(b_k*N + idx)*DATA_W +: DATA_W] : {DATA_W{1'b0}};
        end
    endgenerate

    // -------------------------------------------------------------------------
    // Control FSM
    // -------------------------------------------------------------------------
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            state          <= ST_IDLE;
            step           <= {COUNT_W{1'b0}};
            a_reg          <= {(N*N*DATA_W){1'b0}};
            b_reg          <= {(N*N*DATA_W){1'b0}};
            busy           <= 1'b0;
            done           <= 1'b0;
            compute_cycles <= 16'd0;
        end else begin
            case (state)
                ST_IDLE: begin
                    done <= 1'b0;
                    if (start) begin
                        a_reg          <= mat_a_flat;
                        b_reg          <= mat_b_flat;
                        step           <= {COUNT_W{1'b0}};
                        compute_cycles <= 16'd0;
                        busy           <= 1'b1;
                        state          <= ST_CLEAR;
                    end else begin
                        busy <= 1'b0;
                    end
                end

                ST_CLEAR: begin
                    step  <= {COUNT_W{1'b0}};
                    state <= ST_COMPUTE;
                end

                ST_COMPUTE: begin
                    compute_cycles <= compute_cycles + 16'd1;
                    if (step == TOTAL_STEPS - 1) begin
                        step  <= {COUNT_W{1'b0}};
                        state <= ST_DONE;
                    end else begin
                        step <= step + {{(COUNT_W-1){1'b0}}, 1'b1};
                    end
                end

                ST_DONE: begin
                    busy  <= 1'b0;
                    done  <= 1'b1;
                    state <= ST_IDLE;
                end

                default: begin
                    state <= ST_IDLE;
                    busy  <= 1'b0;
                    done  <= 1'b0;
                end
            endcase
        end
    end

    // -------------------------------------------------------------------------
    // Systolic Array Core
    // -------------------------------------------------------------------------
    systolic_array #(
        .N     (N),
        .DATA_W(DATA_W),
        .ACC_W (ACC_W)
    ) u_array (
        .clk       (clk),
        .rst_n     (rst_n),
        .en        (pe_en),
        .clear_acc (pe_clear),
        .a_in_flat (a_in_skewed),
        .b_in_flat (b_in_skewed),
        .c_out_flat(mat_c_flat)
    );

endmodule
