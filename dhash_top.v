module dhash_top (

    input clk,
    input reset,
    input valid,
    input [7:0] pixel_in,

    input [63:0] stored_hash,
    input [6:0] threshold,

    output duplicate

);

wire [7:0] down_pixel;
wire down_valid;
wire [2:0] down_row;
wire [3:0] down_col;

wire [63:0] hash_out;
wire [63:0] diff;
wire [6:0] distance;

image_downsample u_downsample (

    .clk(clk),
    .reset(reset),
    .valid(valid),
    .pixel_in(pixel_in),

    .out_pixel(down_pixel),
    .out_valid(down_valid),
    .out_row(down_row),
    .out_col(down_col)

);

dhash u_dhash (

    .clk(clk),
    .reset(reset),
    .valid(down_valid),

    .pixel_in(down_pixel),

    .hash(hash_out)

);

comparator u_comparator (

    .hashA(hash_out),
    .hashB(stored_hash),

    .diff(diff)

);

popcount64 u_popcount (

    .in(diff),

    .count(distance)

);

threshold_check u_threshold (

    .distance(distance),
    .threshold(threshold),

    .duplicate(duplicate)

);

endmodule
