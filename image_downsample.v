// ============================================================
//  image_downsample.v  (256x256 edition)
//  Subsamples a 256x256 pixel stream to a 9x8 grid for dHash.
//
//  Row stride  : 256 / 8 = 32  -> sample every 32nd row
//                row_cnt[4:0] == 5'b00000  (free bit-slice, no comparator)
//
//  Column step : 256 / 9 ~= 28.4 -> truncated to 28
//                position = i * 28 = (i<<4) + (i<<3) + (i<<2)
//                           zero hardware multiplier needed
//
//  8-bit counters cover 0..255 exactly.
// ============================================================

module image_downsample (
    input             clk,
    input             reset,
    input             valid,
    input      [7:0]  pixel_in,    // grayscale after rgb_to_gray
    output reg [7:0]  out_pixel,
    output reg        out_valid,
    output reg [2:0]  out_row,
    output reg [3:0]  out_col
);

    reg [7:0] row_cnt;     // 0..255 row position
    reg [7:0] col_cnt;     // 0..255 column position
    reg [3:0] out_col_idx; // which sample column we are expecting (0..8)

    // Sample every 32nd row: row_cnt lower 5 bits all zero
    wire sample_row = (row_cnt[4:0] == 5'b00000);

    // Column position for current sample index: idx * 28
    //   28 = 16 + 8 + 4  =>  (idx<<4) + (idx<<3) + (idx<<2)
    wire [7:0] expected_col = ({4'b0, out_col_idx} << 4)
                            + ({4'b0, out_col_idx} << 3)
                            + ({4'b0, out_col_idx} << 2);

    wire sample_col = (col_cnt == expected_col) && (out_col_idx <= 4'd8);

    always @(posedge clk or posedge reset) begin
        if (reset) begin
            row_cnt     <= 8'b0;
            col_cnt     <= 8'b0;
            out_col_idx <= 4'b0;
            out_pixel   <= 8'b0;
            out_valid   <= 1'b0;
            out_row     <= 3'b0;
            out_col     <= 4'b0;
        end
        else if (valid) begin

            // Output sample
            if (sample_row && sample_col) begin
                out_pixel <= pixel_in;
                out_row   <= row_cnt[7:5];   // bits [7:5] = block row 0..7
                out_col   <= out_col_idx;
                out_valid <= 1'b1;
            end
            else begin
                out_valid <= 1'b0;
            end

            // Advance column sample index
            if (col_cnt == 8'd255) begin
                out_col_idx <= 4'b0;
            end
            else if (sample_col && out_col_idx < 4'd8) begin
                out_col_idx <= out_col_idx + 1;
            end

            // Advance row/col counters
            if (col_cnt == 8'd255) begin
                col_cnt <= 8'b0;
                row_cnt <= (row_cnt == 8'd255) ? 8'b0 : row_cnt + 1;
            end
            else begin
                col_cnt <= col_cnt + 1;
            end

        end
    end

endmodule
