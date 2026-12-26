// =============================================================================
// Module: pe (Processing Element)
// Description: Output-stationary signed MAC unit for INT8 Systolic Array.
//              Passes a_in -> a_out (right) and b_in -> b_out (down),
//              while accumulating a_in * b_in locally in acc_out.
// Standard:    Verilog-2001 (Icarus Verilog compatible)
// =============================================================================

`timescale 1ns/1ps

module pe #(
    parameter DATA_W = 8,
    parameter ACC_W  = 32
)(
    input  wire                      clk,
    input  wire                      rst_n,
    input  wire                      en,
    input  wire                      clear_acc,
    input  wire signed [DATA_W-1:0]  a_in,
    input  wire signed [DATA_W-1:0]  b_in,
    output reg  signed [DATA_W-1:0]  a_out,
    output reg  signed [DATA_W-1:0]  b_out,
    output reg  signed [ACC_W-1:0]   acc_out
);

    wire signed [2*DATA_W-1:0] prod;
    wire signed [ACC_W-1:0]    prod_ext;

    // Signed multiplication and automatic sign-extension to ACC_W bits
    assign prod     = a_in * b_in;
    assign prod_ext = prod;

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            a_out   <= {DATA_W{1'b0}};
            b_out   <= {DATA_W{1'b0}};
            acc_out <= {ACC_W{1'b0}};
        end else if (clear_acc) begin
            a_out   <= {DATA_W{1'b0}};
            b_out   <= {DATA_W{1'b0}};
            acc_out <= {ACC_W{1'b0}};
        end else if (en) begin
            a_out   <= a_in;
            b_out   <= b_in;
            acc_out <= acc_out + prod_ext;
        end
    end

endmodule
