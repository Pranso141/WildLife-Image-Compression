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

wire [63:0] hash_out;
wire        no_motion, local_motion, scene_change;

// ============================================================
// DUT
// ============================================================

motion_top dut (
    .clk(clk),
    .reset(reset),
    .valid(valid),
    .pixel_rgb(pixel_rgb),

    .stored_hash(stored_hash),
    .local_thresh(local_thresh),
    .scene_thresh(scene_thresh),

    .hash_out(hash_out),
    .no_motion(no_motion),
    .local_motion(local_motion),
    .scene_change(scene_change)
);

// ============================================================
// DEBUG WIRES
// ============================================================

wire [7:0] gray_pixel = dut.gray_pixel;
wire [7:0] down_pixel = dut.down_pixel;
wire       down_valid = dut.down_valid;
wire [2:0] down_row   = dut.down_row;
wire [3:0] down_col   = dut.down_col;

wire [63:0] diff     = dut.diff;
wire [6:0]  distance = dut.distance;

// ============================================================
// IMAGE MEMORY
// ============================================================

reg [23:0] image_mem [0:65535];

// ============================================================
// LOAD IMAGE TASK
// ============================================================

task load_image;
    input [8*100:1] filename;
    begin

        $display("");
        $display("Loading image file: %s", filename);

        $readmemh(filename, image_mem);

        $display("First pixel loaded = %h", image_mem[0]);

    end
endtask;

// ============================================================
// SEND FRAME TASK
// ============================================================

task send_frame;

    integer idx;

    begin

        @(negedge clk);
        valid <= 1;

        for (idx = 0; idx < 65536; idx = idx + 1) begin

            @(negedge clk);
            pixel_rgb <= image_mem[idx];

        end

        @(negedge clk);
        valid <= 0;

        // pipeline flush
        repeat(40) @(posedge clk);

    end

endtask;

// ============================================================
// PRINT RESULT
// ============================================================

task print_result;

    input [8*40:1] label;

    begin

        #1;

        $display("-----------------------------------------------------");
        $display("%s", label);
        $display("-----------------------------------------------------");

        $display("hash_out    = %h", hash_out);
        $display("stored_hash = %h", stored_hash);
        $display("diff        = %h", diff);
        $display("distance    = %0d", distance);

        $display(
        "outputs     : no_motion=%0b local_motion=%0b scene_change=%0b",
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

initial begin

    $dumpfile("dump_r2.vcd");
    $dumpvars(0, tb_r2);

    clk = 0;
    reset = 1;
    valid = 0;

    pixel_rgb = 0;
    stored_hash = 0;

    local_thresh = 7'd10;
    scene_thresh = 7'd30;

    repeat(5) @(posedge clk);

    reset = 0;

    $display("");
    $display("=================================================");
    $display("RGB Motion Detection Test");
    $display("=================================================");

    // ========================================================
    // FRAME 0
    // ========================================================

    load_image("frames_hex/frame_0.hex");
    send_frame();

    print_result("FRAME 0");

    stored_hash = hash_out;

    // ========================================================
    // FRAME 1
    // ========================================================

    load_image("frames_hex/frame_1.hex");
    send_frame();

    print_result("FRAME 1");

    stored_hash = hash_out;

    // ========================================================
    // FRAME 2
    // ========================================================

    load_image("frames_hex/frame_2.hex");
    send_frame();

    print_result("FRAME 2");

    stored_hash = hash_out;

    // ========================================================
    // FRAME 3
    // ========================================================

    load_image("frames_hex/frame_3.hex");
    send_frame();

    print_result("FRAME 3");

    stored_hash = hash_out;

    // ========================================================
    // FRAME 4
    // ========================================================

    load_image("frames_hex/frame_4.hex");
    send_frame();

    print_result("FRAME 4");

    stored_hash = hash_out;

    // ========================================================
    // FRAME 5
    // ========================================================

    load_image("frames_hex/frame_5.hex");
    send_frame();

    print_result("FRAME 5");

    stored_hash = hash_out;

    // ========================================================
    // FRAME 6
    // ========================================================

    load_image("frames_hex/frame_6.hex");
    send_frame();

    print_result("FRAME 6");

    stored_hash = hash_out;

    // ========================================================
    // FRAME 7
    // ========================================================

    load_image("frames_hex/frame_7.hex");
    send_frame();

    print_result("FRAME 7");

    $display("");
    $display("All frames processed.");
    $display("");

    $finish;

end

endmodule
