// ============================================================
// bram.v - Single-port BRAM, inferred by Vivado
// ============================================================
`timescale 1ns/1ps

module bram #(
    parameter DATA_WIDTH = 8,
    parameter DEPTH      = 256
)(
    input  wire                     clk,
    input  wire                     write_en,
    input  wire [$clog2(DEPTH)-1:0] address,
    input  wire [DATA_WIDTH-1:0]    data_in,
    output reg  [DATA_WIDTH-1:0]    data_out
);
    (* ram_style = "block" *)
    reg [DATA_WIDTH-1:0] mem [0:DEPTH-1];
    always @(posedge clk) begin
        if (write_en)
            mem[address] <= data_in;
        data_out <= mem[address];
    end
endmodule