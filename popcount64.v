module popcount64 (

    input [63:0] in,
    output reg [6:0] count

);

integer i;

always @(*) begin

    count = 0;

    for (i = 0; i < 64; i = i + 1) begin
        count = count + in[i];
    end

end

endmodule
