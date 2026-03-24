module comparator(
    input [63:0] hashA,
    input [63:0] hashB,
    output [63:0] diff
);
assign diff = hashA ^ hashB;
endmodule
