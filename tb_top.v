`timescale 1ns/1ps

module tb_system_final;

    // --- System Signals ---
    reg clk;
    reg rst_n;
    wire reset = !rst_n;
    reg start_stream;
    wire ctrl_done;
    reg close_output_file;

    // --- Interconnect Wires ---
    wire [23:0] source_rgb;
    wire        source_valid;
    
    // --- Verdict & Status Signals ---
    wire identical, similar, different;
    wire [7:0] debug_leds;
    wire [6:0] hamming_dist = debug_leds[6:0];

    // --- File Handling Variables ---
    integer frame_idx;
    reg [255:0] current_in_file;
    reg [255:0] current_out_file;

    // --- 1. Clock Generation (100MHz) ---
    initial clk = 0;
    always #5 clk = ~clk;

    // --- 2. Instantiate Image Source ---
    image_read #(
        .WIDTH(256), .HEIGHT(256),
        .START_UP_DELAY(10)
    ) u_source (
        .clk(clk),
        .rst_n(rst_n),
        .start(start_stream),
        .pixel_rgb(source_rgb),
        .pixel_valid(source_valid),
        .ctrl_done(ctrl_done)
    );

    // --- 3. Instantiate FPGA Design (DUT) ---
    unplugged_top #( .IMAGE_WIDTH(256) ) dut (
        .clk(clk),
        .btnL(reset), 
        .btnU(start_stream), 
        .btnD(1'b0), 
        .valid_in(source_valid),
        .raw_pixel(source_rgb[15:8]), 
        .identical(identical),
        .similar(similar),
        .different(different),
        .debug_leds(debug_leds)
    );

    // --- 4. Instantiate Hex Sink ---
    hex_writer #( .IMAGE_WIDTH(256), .IMAGE_HEIGHT(256) ) u_sink (
        .clk(clk),
        .rst_n(rst_n),
        .enhanced_rgb_out(dut.enhanced_rgb), 
        .final_valid(dut.enhanced_valid),
        .close_file(close_output_file)
    );

    // --- 5. Main Simulation Procedure ---
    initial begin
        // Initial setup
        rst_n = 0;
        start_stream = 0;
        close_output_file = 0;
        
        #500 rst_n = 1; // Long initial reset
        #200;

        $display("\n====================================================");
        $display("   SILICON SENTINEL: EMERGENCY OVERRIDE TESTBENCH   ");
        $display("====================================================");

        for (frame_idx = 1; frame_idx <= 26; frame_idx = frame_idx + 1) begin
            
            // Generate Filenames
            $sformat(current_in_file,  "frame_%0d.hex", frame_idx);
            $sformat(current_out_file, "output_%0d.hex", frame_idx);

            // Force Load: Reset pointers in image_read if possible
            u_source.load_new_file(current_in_file); 
            u_sink.open_output(current_out_file);
            close_output_file = 0;

            #100;
            $display("[T: %0t] >>> PROCESSING FRAME %0d <<<", $time, frame_idx);
            
            // Trigger Stream
            @(posedge clk);
            start_stream = 1;
            @(posedge clk);
            start_stream = 0;

            // --- THE CRITICAL FIX: Fork-Join with forced termination ---
            fork : frame_timeout
                begin
                    // Path A: Wait for hardware to say it's done
                    wait(ctrl_done == 1);
                    $display("[T: %0t] Frame %0d: Hardware finished naturally.", $time, frame_idx);
                    disable frame_timeout;
                end
                begin
                    // Path B: Forced skip after 1.5ms (Enough for 65k pixels @ 100MHz)
                    #1500000; 
                    $display("[T: %0t] Frame %0d: FORCED SKIP (Data Truncated).", $time, frame_idx);
                    disable frame_timeout;
                end
            join

            // Log current results
            #5000; // Final pipeline flush
            $display("Verdict Frame %0d: ID:%b | SIM:%b | DIFF:%b (Dist: %d)", 
                     frame_idx, identical, similar, different, hamming_dist);

            // Wrap up file
            close_output_file = 1;
            @(posedge clk);
            close_output_file = 0;
            
            // --- CRITICAL RESET PULSE ---
            // This clears the internal address counters so Frame 3 starts at 0
            rst_n = 0; 
            #1000; 
            rst_n = 1; 
            #1000;
        end

        $display("\n====================================================");
        $display("   26-FRAME RUN COMPLETE. CHECK YOUR OUTPUT FOLDER. ");
        $display("====================================================");
        $finish;
    end

endmodule