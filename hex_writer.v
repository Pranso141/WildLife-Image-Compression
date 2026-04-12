// ============================================================
// hex_writer.v  -  Output hex capture (simulation only)
// Captures final_valid pixels and writes RRGGBB hex file.
// open_output task called from testbench with plain string.
// ============================================================
`timescale 1ns/1ps

module hex_writer #(
    parameter IMAGE_WIDTH  = 256,
    parameter IMAGE_HEIGHT = 256
)(
    input wire        clk,
    input wire        rst_n,
    input wire [23:0] enhanced_rgb_out,
    input wire        final_valid,
    input wire        close_file
);
    integer fp        = 0;
    integer pix_count = 0;

    task open_output;
        input [255:0] fname;
        begin
            if (fp != 0) $fclose(fp);
            fp = $fopen(fname, "w");
            pix_count = 0;
            if (fp == 0) $fatal(1, "[hex_writer] Cannot open: %s", fname);
            else         $display("[hex_writer] Opened: %s", fname);
        end
    endtask

    always @(posedge clk) begin
        if (close_file && fp != 0) begin
            $fclose(fp);
            $display("[hex_writer] Closed after %0d pixels.", pix_count);
            fp = 0;
        end
    end

    always @(posedge clk) begin
        if (final_valid && fp != 0) begin
            $fwrite(fp, "%02h%02h%02h\n",
                enhanced_rgb_out[23:16],
                enhanced_rgb_out[15:8],
                enhanced_rgb_out[7:0]);
            pix_count = pix_count + 1;
        end
    end
endmodule