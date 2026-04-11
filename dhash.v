module dhash (
    input clk,
    input reset,
    input valid,
    input [7:0] pixel_in,
    output reg [63:0] hash
);

reg [7:0] prev_pixel;
reg [2:0] row;
reg [3:0] col;
reg       has_prev;

always @(posedge clk or posedge reset) begin
    if (reset) begin
        hash      <= 64'b0;
        prev_pixel <= 8'b0;
        row       <= 3'b0;
        col       <= 4'b0;
        has_prev  <= 1'b0;
    end
    else if (valid) begin
        if (col == 4'd0) begin
            // First pixel of row: store, no comparison yet
            prev_pixel <= pixel_in;
            has_prev   <= 1'b1;
            col        <= 4'd1;
        end
        else begin
            // Compare with previous
            hash      <= (hash << 1) | (prev_pixel > pixel_in ? 1'b1 : 1'b0);
            prev_pixel <= pixel_in;
            if (col == 4'd8) begin
                col <= 4'd0;
                row <= row + 1;
                has_prev <= 1'b0;
            end
            else begin
                col <= col + 1;
            end
        end
    end
end

endmodule
