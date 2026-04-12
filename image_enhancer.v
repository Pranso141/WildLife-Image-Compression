`timescale 1ns/1ps
// ============================================================
// image_enhancer.v  (PART B)
// STAGES:
//   1. Double-Pass Median Filter
//   2. Zero-BRAM Combinational Contrast Stretch
//   3. Night Vision (gamma LUT + channel rebalance)
// ============================================================

module image_enhancer #(
    parameter IMAGE_WIDTH  = 256,
    parameter IMAGE_HEIGHT = 256
)(
    input  wire        clk,
    input  wire        rst_n,
    input  wire [23:0] pixel_rgb,
    input  wire        pixel_valid,
    output wire [23:0] enhanced_rgb_out,
    output wire        final_valid
);

    // -------------------------------------------------------
    // STAGE 1: Double-Pass Median Filter
    // -------------------------------------------------------
    wire [7:0] med1_r, med1_g, med1_b;
    wire       vld_med1;

    median_filter #(.IMAGE_WIDTH(IMAGE_WIDTH)) u_med1_R (.clk(clk), .rst_n(rst_n), .valid(pixel_valid), .pixel_in(pixel_rgb[23:16]), .pixel_out(med1_r), .out_valid(vld_med1));
    median_filter #(.IMAGE_WIDTH(IMAGE_WIDTH)) u_med1_G (.clk(clk), .rst_n(rst_n), .valid(pixel_valid), .pixel_in(pixel_rgb[15:8]),  .pixel_out(med1_g), .out_valid());
    median_filter #(.IMAGE_WIDTH(IMAGE_WIDTH)) u_med1_B (.clk(clk), .rst_n(rst_n), .valid(pixel_valid), .pixel_in(pixel_rgb[7:0]),   .pixel_out(med1_b), .out_valid());

    wire [7:0] med2_r, med2_g, med2_b;
    wire       vld_med2;

    median_filter #(.IMAGE_WIDTH(IMAGE_WIDTH)) u_med2_R (.clk(clk), .rst_n(rst_n), .valid(vld_med1), .pixel_in(med1_r), .pixel_out(med2_r), .out_valid(vld_med2));
    median_filter #(.IMAGE_WIDTH(IMAGE_WIDTH)) u_med2_G (.clk(clk), .rst_n(rst_n), .valid(vld_med1), .pixel_in(med1_g), .pixel_out(med2_g), .out_valid());
    median_filter #(.IMAGE_WIDTH(IMAGE_WIDTH)) u_med2_B (.clk(clk), .rst_n(rst_n), .valid(vld_med1), .pixel_in(med1_b), .pixel_out(med2_b), .out_valid());

    // -------------------------------------------------------
    // STAGE 2: Combinational Contrast Stretch
    // -------------------------------------------------------
    localparam [7:0] BLACK_LEVEL = 8'd25;
    localparam [3:0] GAIN        = 4'd2;

    wire signed [12:0] str_r = ($signed({1'b0, med2_r}) - $signed({1'b0, BLACK_LEVEL})) * $signed({1'b0, GAIN});
    wire signed [12:0] str_g = ($signed({1'b0, med2_g}) - $signed({1'b0, BLACK_LEVEL})) * $signed({1'b0, GAIN});
    wire signed [12:0] str_b = ($signed({1'b0, med2_b}) - $signed({1'b0, BLACK_LEVEL})) * $signed({1'b0, GAIN});

    wire [7:0] cs_r = (str_r < 0) ? 8'd0 : (str_r > 255) ? 8'd255 : str_r[7:0];
    wire [7:0] cs_g = (str_g < 0) ? 8'd0 : (str_g > 255) ? 8'd255 : str_g[7:0];
    wire [7:0] cs_b = (str_b < 0) ? 8'd0 : (str_b > 255) ? 8'd255 : str_b[7:0];

    // vld_med2 is the valid signal going into stage 3
    // Contrast stretch is purely combinational so valid passes straight through

    // -------------------------------------------------------
    // STAGE 3: Night Vision
    // -------------------------------------------------------
    wire [7:0] nv_r, nv_g, nv_b;
    wire       vld_nv;

    night_vision u_night_vision (
        .clk      (clk),
        .rst_n    (rst_n),
        .valid_in (vld_med2),
        .r_in     (cs_r),
        .g_in     (cs_g),
        .b_in     (cs_b),
        .r_out    (nv_r),
        .g_out    (nv_g),
        .b_out    (nv_b),
        .valid_out(vld_nv)
    );

    // -------------------------------------------------------
    // Output
    // -------------------------------------------------------
    assign enhanced_rgb_out = {nv_r, nv_g, nv_b};
    assign final_valid      = vld_nv;

endmodule


// ============================================================
// night_vision.v - Stage 3 of image_enhancer
// Gamma LUT (sqrt-based) + green channel boost for night look
// ============================================================
`timescale 1ns/1ps

