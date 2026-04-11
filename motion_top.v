// ============================================================
//  motion_top.v  -  Round 2 Top Module
//  Pipeline: RGB pixel stream -> grayscale -> downsample ->
//            dHash -> XOR -> popcount -> dual-threshold decision
//
//  Input: 256x256 24-bit RGB, 1 pixel per clock when valid=1
//  Outputs:
//    no_motion     : current frame is static vs previous
//    local_motion  : partial pixel changes detected
//    scene_change  : major scene shift detected
//    hash_out      : 64-bit signature for external storage/compare
// ============================================================

module motion_top (
    input         clk,
    input         reset,
    input         valid,
    input  [23:0] pixel_rgb,       // {R[7:0], G[7:0], B[7:0]}
    input  [63:0] stored_hash,     // previous frame signature (from BRAM)
    input  [6:0]  local_thresh,    // motion sensitivity  (default: 10)
    input  [6:0]  scene_thresh,    // scene-change level  (default: 30)
    output [63:0] hash_out,        // current frame signature
    output        no_motion,
    output        local_motion,
    output        scene_change
);

    // --------------------------------------------------------
    // Stage 0: RGB -> Grayscale  (purely combinational)
    // --------------------------------------------------------
    wire [7:0] gray_pixel;
    rgb_to_gray u_rgb2gray (
        .pixel_rgb (pixel_rgb),
	.pixel_gray(gray_pixel)
    );

    // --------------------------------------------------------
    // Stage 1: Downsample 256x256 -> 9x8
    // --------------------------------------------------------
    wire [7:0] down_pixel;
    wire       down_valid;
    wire [2:0] down_row;
    wire [3:0] down_col;

    image_downsample u_downsample (
        .clk      (clk),
        .reset    (reset),
        .valid    (valid),
        .pixel_in (gray_pixel),
        .out_pixel(down_pixel),
        .out_valid(down_valid),
        .out_row  (down_row),
        .out_col  (down_col)
    );

    // --------------------------------------------------------
    // Stage 2: dHash signature generation
    // --------------------------------------------------------
    dhash u_dhash (
        .clk     (clk),
        .reset   (reset),
        .valid   (down_valid),
        .pixel_in(down_pixel),
        .hash    (hash_out)
    );
    // --------------------------------------------------------
    // Stage 3: XOR comparison against stored signature
    // --------------------------------------------------------
    wire [63:0] diff;

    comparator u_comparator (
        .hashA(hash_out),
        .hashB(stored_hash),
        .diff (diff)
    );
		
    // --------------------------------------------------------
    // Stage 4: Hamming distance (popcount)
    // --------------------------------------------------------
    wire [6:0] distance;

    popcount64 u_popcount (
        .in   (diff),
        .count(distance)
    );

    // --------------------------------------------------------
    // Stage 5: Dual-threshold motion classification
    // --------------------------------------------------------
    motion_detect u_motion (
        .distance    (distance),
        .local_thresh(local_thresh),
        .scene_thresh(scene_thresh),
        .no_motion   (no_motion),
        .local_motion(local_motion),
        .scene_change(scene_change)
    );

endmodule
