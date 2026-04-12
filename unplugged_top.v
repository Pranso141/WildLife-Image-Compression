`timescale 1ns/1ps
// ============================================================
// unplugged_top.v
//
// Full per-image pipeline:
//   raw_pixel_in + valid_in
//        |
//   image_enhancer  (median x2 -> contrast stretch -> night vision)
//        |
//   enhanced_rgb_out + final_valid
//        |___________________________________
//        |                                   |
//   rgb_to_gray                        (captured by hex_writer
//        |                               in the plugged version)
//   image_downsample
//        |
//   dhash  --> current_hash
//        |
//   [latch previous hash on frame boundary]
//        |
//   comparator (current_hash XOR prev_hash)
//        |
//   popcount64
//        |
//   similarity_evaluator
//        |
//   identical / similar / different  +  debug_leds (hamming distance)
//
// Frame boundary detection:
//   When final_valid falls after being high (end of enhanced stream),
//   current_hash is latched into prev_hash_reg so the NEXT frame
//   can be compared against it.
// ============================================================

module unplugged_top #(
    parameter IMAGE_WIDTH  = 256,
    parameter IMAGE_HEIGHT = 256
)(
    input        clk,
    input        reset,         // active-high synchronous reset
    input        valid_in,      // pixel stream valid (from testbench / image_read)
    input  [7:0] raw_pixel_in,  // 8-bit grayscale input pixel

    output       identical,     // LED: current frame hash == previous frame hash
    output       similar,       // LED: hamming distance <= sim_thresh
    output       different,     // LED: hamming distance >  sim_thresh
    output [7:0] debug_leds     // LEDs[7:0] = {1'b0, hamming_distance[6:0]}
);

    wire rst_n = ~reset;

    // -------------------------------------------------------
    // 1.  Image Enhancement
    //     Input:  8-bit gray fed as {g,g,g} 24-bit RGB
    //     Output: enhanced_rgb (24-bit), final_valid
    // -------------------------------------------------------
    wire [23:0] enhanced_rgb;
    wire        final_valid;

    image_enhancer #(
        .IMAGE_WIDTH (IMAGE_WIDTH),
        .IMAGE_HEIGHT(IMAGE_HEIGHT)
    ) u_image_enhancer (
        .clk             (clk),
        .rst_n           (rst_n),
        .pixel_valid     (valid_in),
        .pixel_rgb       ({raw_pixel_in, raw_pixel_in, raw_pixel_in}),
        .enhanced_rgb_out(enhanced_rgb),
        .final_valid     (final_valid)
    );

    // -------------------------------------------------------
    // 2.  Hash Pipeline on Enhanced Output
    //     rgb_to_gray -> image_downsample -> dhash
    // -------------------------------------------------------
    wire [7:0] gray_pixel;
    rgb_to_gray u_rgb2gray (
        .pixel_rgb (enhanced_rgb),
        .pixel_gray(gray_pixel)
    );

    wire [7:0] down_pixel;
    wire       down_valid;
    image_downsample u_downsample (
        .clk      (clk),
        .reset    (reset),
        .valid    (final_valid),
        .pixel_in (gray_pixel),
        .out_pixel(down_pixel),
        .out_valid(down_valid),
        .out_row  (),           // not needed at top level
        .out_col  ()
    );

    wire [63:0] current_hash;
    dhash u_dhash (
        .clk      (clk),
        .reset    (reset),
        .valid    (down_valid),
        .pixel_in (down_pixel),
        .hash     (current_hash)
    );

    // -------------------------------------------------------
    // 3.  Frame-boundary latch
    //     prev_hash_reg holds the hash of the LAST completed frame.
    //     We detect the falling edge of final_valid to know the
    //     enhanced pixel stream has finished for this frame.
    //     At that point current_hash is stable and we latch it.
    // -------------------------------------------------------
    reg        final_valid_r;
    wire       frame_done = final_valid_r & ~final_valid; // falling edge

    reg [63:0] prev_hash_reg;

    always @(posedge clk) begin
        if (reset) begin
            final_valid_r <= 1'b0;
            prev_hash_reg <= 64'd0;
        end else begin
            final_valid_r <= final_valid;
            if (frame_done)
                prev_hash_reg <= current_hash;
        end
    end

    // -------------------------------------------------------
    // 4.  Comparator -> Popcount -> Similarity
    // -------------------------------------------------------
    wire [63:0] diff;
    wire [6:0]  hamming_distance;

    comparator u_comparator (
        .hashA(current_hash),
        .hashB(prev_hash_reg),
        .diff (diff)
    );

    popcount64 u_popcount (
        .in   (diff),
        .count(hamming_distance)
    );

    similarity_evaluator u_evaluator (
        .distance  (hamming_distance),
        .sim_thresh(7'd15),
        .identical (identical),
        .similar   (similar),
        .different (different)
    );

    assign debug_leds = {1'b0, hamming_distance};

endmodule