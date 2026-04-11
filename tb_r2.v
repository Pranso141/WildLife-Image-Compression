// ============================================================
//  tb_r2.v  --  Round 2 Testbench (motion_top)
//  256x256 24-bit RGB -> rgb_to_gray -> downsample -> dHash
//                     -> XOR -> popcount -> dual threshold
//
//  Signals displayed at end of every test:
//    pixel_rgb    : 24-bit RGB input to DUT
//    gray_pixel   : 8-bit luminance after rgb_to_gray
//    down_pixel   : pixel value at each 9x8 sample point
//    down_row/col : grid coordinates of each sample
//    hash_out     : 64-bit dHash signature of current frame
//    stored_hash  : 64-bit reference signature (previous frame)
//    diff         : hash_out XOR stored_hash
//    distance     : popcount(diff) = Hamming distance (0-64)
//    local_thresh : lower bound (default 10)
//    scene_thresh : upper bound (default 30)
//    no_motion    : distance <= local_thresh
//    local_motion : local_thresh < distance <= scene_thresh
//    scene_change : distance > scene_thresh
// ============================================================

`timescale 1ns/1ps

module tb_r2;

// ---- clock ----
reg clk, reset;
always #5 clk = ~clk;

// ---- DUT ports ----
reg  [23:0] pixel_rgb;
reg         valid;
reg  [63:0] stored_hash;
reg  [6:0]  local_thresh;
reg  [6:0]  scene_thresh;

wire [63:0] hash_out;
wire        no_motion, local_motion, scene_change;

// ---- DUT ----
motion_top dut (
    .clk         (clk),
    .reset       (reset),
    .valid       (valid),
    .pixel_rgb   (pixel_rgb),
    .stored_hash (stored_hash),
    .local_thresh(local_thresh),
    .scene_thresh(scene_thresh),
    .hash_out    (hash_out),
    .no_motion   (no_motion),
    .local_motion(local_motion),
    .scene_change(scene_change)
);

// ---- Internal pipeline signals via hierarchy ----
wire [7:0]  gray_pixel = dut.gray_pixel;
wire [7:0]  down_pixel = dut.down_pixel;
wire        down_valid = dut.down_valid;
wire [2:0]  down_row   = dut.down_row;
wire [3:0]  down_col   = dut.down_col;
wire [63:0] diff       = dut.diff;
wire [6:0]  distance   = dut.distance;

// ============================================================
//  Pixel pattern functions
// ============================================================

// XOR-gradient: smooth texture across image
function [23:0] px_grad;
    input [7:0] r, c, offset;
    reg [7:0] v;
    begin v = ((r ^ c) << 1) + offset; px_grad = {v, v, v}; end
endfunction

// Inverted gradient: reverses every horizontal transition
function [23:0] px_inv;
    input [7:0] r, c;
    reg [7:0] v;
    begin v = 8'd255 - ((r ^ c) << 1); px_inv = {v, v, v}; end
endfunction

// Checkerboard: alternating 50/200, crosses local_motion zone
function [23:0] px_checker;
    input [7:0] r, c;
    reg [7:0] v;
    begin
        v = ((r[0] ^ c[0]) == 1) ? 8'd200 : 8'd50;
        px_checker = {v, v, v};
    end
endfunction

// ============================================================
//  Frame send tasks
// ============================================================
task send_grad;
    input [7:0] offset;
    integer r, c;
    begin
        for (r = 0; r < 256; r = r + 1)
            for (c = 0; c < 256; c = c + 1) begin
                @(negedge clk);
                valid     <= 1;
                pixel_rgb <= px_grad(r[7:0], c[7:0], offset);
            end
        @(negedge clk); valid <= 0;
        repeat(10) @(posedge clk);
    end
endtask

task send_inv;
    integer r, c;
    begin
        for (r = 0; r < 256; r = r + 1)
            for (c = 0; c < 256; c = c + 1) begin
                @(negedge clk);
                valid     <= 1;
                pixel_rgb <= px_inv(r[7:0], c[7:0]);
            end
        @(negedge clk); valid <= 0;
        repeat(10) @(posedge clk);
    end
endtask

task send_checker;
    integer r, c;
    begin
        for (r = 0; r < 256; r = r + 1)
            for (c = 0; c < 256; c = c + 1) begin
                @(negedge clk);
                valid     <= 1;
                pixel_rgb <= px_checker(r[7:0], c[7:0]);
            end
        @(negedge clk); valid <= 0;
        repeat(10) @(posedge clk);
    end
endtask

// ============================================================
//  Downsample monitor -- fires once per sampled row
// ============================================================
integer last_row_logged;
always @(posedge clk) begin
    if (down_valid && (down_row != last_row_logged)) begin
        $display("    [dsamp] row=%0d  col=%0d  gray_in=%3d  down_pixel=%3d",
            down_row, down_col, gray_pixel, down_pixel);
        last_row_logged = down_row;
    end
end

// ============================================================
//  Print full pipeline state
// ============================================================
task print_result;
    input [8*40:1] label;
    begin
        #1;
        $display("  +---------------------------------------------------------+");
        $display("  | %-55s |", label);
        $display("  +---------------------------------------------------------+");
        $display("  | hash_out    = %h                    |", hash_out);
        $display("  | stored_hash = %h                    |", stored_hash);
        $display("  | diff        = %h                    |", diff);
        $display("  | distance    = %2d  (popcount of XOR, range 0-64)         |", distance);
        $display("  | thresholds  : local=%2d   scene=%2d                       |",
                    local_thresh, scene_thresh);
        $display("  | output      : no_motion=%0b  local_motion=%0b  scene_change=%0b |",
                    no_motion, local_motion, scene_change);
        $display("  +---------------------------------------------------------+");
    end
endtask

// ============================================================
//  MAIN TEST SEQUENCE
// ============================================================
reg [63:0] ref_hash;

initial begin
    $dumpfile("dump_r2.vcd");
    $dumpvars(0, tb_r2);

    clk = 0; reset = 1; valid = 0;
    pixel_rgb = 0; stored_hash = 0;
    local_thresh  = 7'd10;
    scene_thresh  = 7'd30;
    last_row_logged = -1;

    repeat(4) @(posedge clk);
    reset = 0;

    $display("");
    $display("=============================================================");
    $display("  UNPLUGGED HACKATHON -- Friendly State Machines");
    $display("  Round 2: 256x256 RGB Motion Detection");
    $display("  Pipeline: rgb_to_gray -> downsample -> dHash -> XOR ->");
    $display("            popcount -> dual threshold");
    $display("  Thresholds: local=%0d  scene=%0d", local_thresh, scene_thresh);
    $display("=============================================================");

    // ---------------------------------------------------------
    // TEST 1: Reference frame, stored_hash=0
    // ---------------------------------------------------------
    $display("");
    $display("--- TEST 1: Reference Frame (stored_hash=0) ---");
    $display("  Capturing the baseline 64-bit dHash signature.");
    last_row_logged = -1;
    send_grad(8'd0);
    ref_hash = hash_out;
    print_result("TEST 1: Reference Frame (stored=0)      ");

    // ---------------------------------------------------------
    // TEST 2: Identical frame
    // ---------------------------------------------------------
    $display("");
    $display("--- TEST 2: Identical Frame ---");
    $display("  Same pixels. diff=0, distance=0. Expect no_motion=1.");
    stored_hash = ref_hash;
    last_row_logged = -1;
    send_grad(8'd0);
    print_result("TEST 2: Identical Frame                 ");

    // ---------------------------------------------------------
    // TEST 3: Brightness shift +5
    // ---------------------------------------------------------
    $display("");
    $display("--- TEST 3: Uniform Brightness Shift (+5 offset) ---");
    $display("  dHash stores gradient direction only.");
    $display("  Uniform shift does not change any comparison bit.");
    $display("  hash unchanged -> distance=0. Expect no_motion=1.");
    stored_hash = ref_hash;
    last_row_logged = -1;
    send_grad(8'd5);
    print_result("TEST 3: Brightness +5 (lighting invariant)");

    // ---------------------------------------------------------
    // TEST 4: Checkerboard (partial structural change)
    // ---------------------------------------------------------
    $display("");
    $display("--- TEST 4: Checkerboard Pattern ---");
    $display("  Structural change vs gradient. Some bits flip.");
    $display("  Expect distance in (local_thresh, scene_thresh] -> local_motion=1.");
    stored_hash = ref_hash;
    last_row_logged = -1;
    send_checker();
    print_result("TEST 4: Checkerboard (partial change)   ");

    // ---------------------------------------------------------
    // TEST 5: Inverted gradient (full scene change)
    // ---------------------------------------------------------
    $display("");
    $display("--- TEST 5: Inverted Gradient ---");
    $display("  Every horizontal gradient flips direction.");
    $display("  All 64 hash bits invert -> distance=64. Expect scene_change=1.");
    stored_hash = ref_hash;
    last_row_logged = -1;
    send_inv();
    print_result("TEST 5: Inverted Gradient (scene change)");

    $display("");
    $display("=============================================================");
    $display("  All 5 tests complete.");
    $display("=============================================================");
    $display("");
    $finish;
end

endmodule
