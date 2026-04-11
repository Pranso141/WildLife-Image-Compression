// ============================================================
//  motion_top.v  (Corrected Version)
//  Pipeline:
//
//  RGB -> Grayscale -> Downsample -> dHash
//      -> XOR -> Popcount -> Motion Detect
//
//  Input: 256x256 RGB stream
// ============================================================

module motion_top (

    input         clk,
    input         reset,
    input         valid,
    input   wire  frame_start,
    input  [23:0] pixel_rgb,     // {R,G,B}

    input  [63:0] stored_hash,

    input  [6:0]  local_thresh,
    input  [6:0]  scene_thresh,

    output [63:0] hash_out,

    output        no_motion,
    output        local_motion,
    output        scene_change
);


    // =====================================================
    // Stage 0: RGB → Grayscale
    // =====================================================
    assign stored_harsh[0] = 0;
    wire [7:0] gray_pixel;

parameter HISTORY_DEPTH = 16; // Number of previous frames to remember
integer i;

// --- 1. BRAM Inference ---
// Using the Basys 3's dedicated Block RAM resources.
(* ram_style = "block" *) reg [63:0] signature_history [0:HISTORY_DEPTH-1];

// --- 2. End-of-Frame Trigger ---
// Detect the falling edge of frame_start (since it's high during the frame).
reg frame_start_q;
always @(posedge clk) frame_start_q <= frame_start;
wire end_of_frame = (frame_start_q && !frame_start);

// --- 3. Update History (Shift Register logic) ---
always @(posedge clk or posedge reset) begin
    if (reset) begin
        for (i = 0; i < HISTORY_DEPTH; i = i + 1)
            signature_history[i] <= 64'b0;
    end else if (end_of_frame) begin
        // Shift history: Most recent frame is at [0]
        for (i = HISTORY_DEPTH-1; i > 0; i = i - 1)
            signature_history[i] <= signature_history[i-1];
        
        signature_history[0] <= hash_out; // Store new frame signature
    end
end

    rgb_to_gray u_rgb2gray (
        .pixel_rgb  (pixel_rgb),
        .pixel_gray (gray_pixel)
    );



    // =====================================================
    // Stage 1: Downsample 256x256 → 9x8
    // =====================================================

    wire [7:0] down_pixel;
    wire       down_valid;
    wire [2:0] down_row;
    wire [3:0] down_col;

    image_downsample u_downsample (

        .clk       (clk),
        .reset     (reset),
        .valid     (valid),

        .pixel_in  (gray_pixel),

        .out_pixel (down_pixel),
        .out_valid (down_valid),

        .out_row   (down_row),
        .out_col   (down_col)
    );



    // =====================================================
    // Stage 2: dHash Generator
    // =====================================================

    dhash u_dhash (

        .clk      (clk),
        .reset    (reset),

        .valid    (down_valid),

        .pixel_in (down_pixel),

        .hash     (hash_out)
    );


// ... [Stage 2: dHash generator is here] ...

// --- ADD SECTION 4 HERE ---
reg seen_before;
always @(*) begin
    seen_before = 1'b0;
    for (i = 1; i < HISTORY_DEPTH; i = i + 1) begin
        if (signature_history[i] == hash_out) begin
            seen_before = 1'b1;
        end
    end
end

// ... [Stage 3 and 4 continue here] ...
    // =====================================================
    // Stage 3: XOR Comparator
    // =====================================================

comparator u_comparator (
    .hashA(hash_out),
    .hashB(signature_history[0]), // Points to the most recent BRAM slot
    .diff (diff)
);
    // =====================================================
    // Stage 4: Popcount (Hamming Distance)
    // =====================================================

    wire [6:0] distance;

    popcount64 u_popcount (

        .in    (diff),
        .count (distance)
    );



    // =====================================================
    // Stage 5: Motion Classification
    // =====================================================

    motion_detect u_motion (

        .distance     (distance),

        .local_thresh (local_thresh),
        .scene_thresh (scene_thresh),

        .no_motion    (no_motion),
        .local_motion (local_motion),
        .scene_change (scene_change)
    );

endmodule
