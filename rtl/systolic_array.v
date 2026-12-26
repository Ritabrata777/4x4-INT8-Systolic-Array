// =============================================================================
// Module: systolic_array
// Description: Parameterized N x N output-stationary systolic array.
//              Matrix A rows flow left-to-right across each row.
//              Matrix B columns flow top-to-bottom down each column.
//              Accumulated matrix C stays stationary inside each PE.
//
// Flattened Port Mapping (row-major):
//   a_in_flat[r*DATA_W +: DATA_W]           -> row r left-edge input
//   b_in_flat[c*DATA_W +: DATA_W]           -> col c top-edge input
//   c_out_flat[(r*N + c)*ACC_W +: ACC_W]    -> C[r][c] accumulator output
//
// Standard:    Verilog-2001 (Icarus Verilog compatible)
// =============================================================================

`timescale 1ns/1ps

module systolic_array #(
    parameter N      = 4,
    parameter DATA_W = 8,
    parameter ACC_W  = 32
)(
    input  wire                        clk,
    input  wire                        rst_n,
    input  wire                        en,
    input  wire                        clear_acc,
    input  wire [N*DATA_W-1:0]         a_in_flat,
    input  wire [N*DATA_W-1:0]         b_in_flat,
    output wire [N*N*ACC_W-1:0]        c_out_flat
);

    // Internal horizontal (A) and vertical (B) interconnect buses
    wire signed [DATA_W-1:0] a_bus [0:N-1][0:N];
    wire signed [DATA_W-1:0] b_bus [0:N][0:N-1];

    genvar r, c;

    // Drive left edge (A rows) and top edge (B columns)
    generate
        for (r = 0; r < N; r = r + 1) begin : GEN_A_EDGE
            assign a_bus[r][0] = a_in_flat[r*DATA_W +: DATA_W];
        end
        for (c = 0; c < N; c = c + 1) begin : GEN_B_EDGE
            assign b_bus[0][c] = b_in_flat[c*DATA_W +: DATA_W];
        end
    endgenerate

    // Instantiate N x N mesh of Processing Elements
    generate
        for (r = 0; r < N; r = r + 1) begin : GEN_ROW
            for (c = 0; c < N; c = c + 1) begin : GEN_COL
                wire signed [ACC_W-1:0] pe_acc;

                pe #(
                    .DATA_W(DATA_W),
                    .ACC_W (ACC_W)
                ) u_pe (
                    .clk      (clk),
                    .rst_n    (rst_n),
                    .en       (en),
                    .clear_acc(clear_acc),
                    .a_in     (a_bus[r][c]),
                    .b_in     (b_bus[r][c]),
                    .a_out    (a_bus[r][c+1]),
                    .b_out    (b_bus[r+1][c]),
                    .acc_out  (pe_acc)
                );

                assign c_out_flat[(r*N + c)*ACC_W +: ACC_W] = pe_acc;
            end
        end
    endgenerate

endmodule
