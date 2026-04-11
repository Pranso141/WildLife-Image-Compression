module tb_r2;

// ============================================================
// CLOCK
// ============================================================

reg clk, reset;
always #5 clk = ~clk;

// ============================================================
// DUT PORTS
// ============================================================

reg  [23:0] pixel_rgb;
reg         valid;
reg  [63:0] stored_hash;
reg  [6:0]  local_thresh;
reg  [6:0]  scene_thresh;
reg frame_start; 
wire [63:0] hash_out;
wire        no_motion, local_motion, scene_change;

// ============================================================
// DUT
// ============================================================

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

// ============================================================
// INTERNAL DEBUG SIGNALS
// ============================================================

wire [7:0]  gray_pixel = dut.gray_pixel;
wire [7:0]  down_pixel = dut.down_pixel;
wire        down_valid = dut.down_valid;
wire [2:0]  down_row   = dut.down_row;
wire [3:0]  down_col   = dut.down_col;
wire [63:0] diff       = dut.diff;
wire [6:0]  distance   = dut.distance;

// ============================================================
// IMAGE MEMORY
// ============================================================

reg [23:0] image_mem [0:65535];

// ============================================================
// LOAD IMAGE
// ============================================================

task load_image;

    input [8*100:1] filename;

    begin

        $display("");
        $display("Loading image: %s", filename);

        $readmemh(filename, image_mem);

    end

endtask;


// ============================================================
// SEND FRAME
// ============================================================

task send_frame;

    integer idx;

    begin
	valid <=1;
        for (idx = 0; idx < 65536; idx = idx + 1) begin

            @(negedge clk);

            valid     <= 1;
            pixel_rgb <= image_mem[idx];

        end

        @(negedge clk);
        valid <= 0;
        repeat(10) @(posedge clk);

    end

endtask;


// ============================================================
// DOWNSAMPLE MONITOR
// ============================================================

integer last_row_logged;

always @(posedge clk) begin

    if (down_valid && (down_row != last_row_logged)) begin

        $display(
        " [dsamp] row=%0d col=%0d gray=%3d down=%3d",
            down_row,
            down_col,
            gray_pixel,
            down_pixel
        );

        last_row_logged = down_row;

    end

end


// ============================================================
// PRINT RESULT
// ============================================================

task print_result;

    input integer frame_number;

    begin

        #1;

        $display("");
        $display("-----------------------------------------------------");

        $display("Frame %0d Results:", frame_number);

        $display("hash_out    = %h", hash_out);
        $display("stored_hash = %h", stored_hash);
        $display("diff        = %h", diff);
        $display("distance    = %0d", distance);

        $display(
        "outputs → no_motion=%0b local_motion=%0b scene_change=%0b",
            no_motion,
            local_motion,
            scene_change
        );

        $display("-----------------------------------------------------");

    end

endtask;


// ============================================================
// MAIN TEST
// ============================================================

reg [63:0] ref_hash;

integer frame_idx;

reg [8*100:1] frame_name;

// CHANGE THIS NUMBER IF YOU HAVE MORE IMAGES
parameter TOTAL_FRAMES = 8;

initial begin
    $dumpfile("dump_r2.vcd");
    $dumpvars(0, tb_r2);

    clk = 0;
    reset = 1;
    valid = 0;

    pixel_rgb = 0;
    stored_hash = 0;

    local_thresh  = 7'd10;
    scene_thresh  = 7'd30;

    last_row_logged = -1;

    repeat(4) @(posedge clk);

    reset = 0;

    $display("");
    $display("==========================================");
    $display(" Multi-Frame Motion Detection Simulation ");
    $display("==========================================");

    // ========================================================
    // FIRST FRAME → REFERENCE
    // ========================================================

    $sformat(
        frame_name,
        "frames_hex/frame_%0d.hex",
        0
    );

    load_image(frame_name);

    send_frame();

    ref_hash = hash_out;

    stored_hash = ref_hash;

    print_result(0);


    // ========================================================
    // PROCESS REMAINING FRAMES
    // ========================================================

    for (frame_idx = 1;
         frame_idx < TOTAL_FRAMES;
         frame_idx = frame_idx + 1)

    begin

        $sformat(
            frame_name,
            "frames_hex/frame_%0d.hex",
            frame_idx
        );

        last_row_logged = -1;

        load_image(frame_name);

        send_frame();

        print_result(frame_idx);

    end

    $display("");
    $display("All frames processed.");
    $display("");

    $finish;

end

endmodule
