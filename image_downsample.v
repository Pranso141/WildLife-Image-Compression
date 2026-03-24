module image_downsample (
    input            clk,
    input            reset,
    input            valid,
    input     [7:0]  pixel_in,
    output reg [7:0] out_pixel,
    output reg       out_valid,
    output reg [2:0] out_row,
    output reg [3:0] out_col
);

reg [6:0] row_cnt;
reg [6:0] col_cnt;
reg [3:0] out_col_idx;

wire sample_row = (row_cnt[3:0] == 4'b0000);

// Zero-extend out_col_idx to 7 bits before shifting to prevent overflow
wire [6:0] expected_col = ({3'b0, out_col_idx} << 3)   // × 8
                        + ({3'b0, out_col_idx} << 2)   // × 4
                        + ({3'b0, out_col_idx} << 1);  // × 2  → total × 14

// Only sample if out_col_idx <= 8 (9 pixels per row = indices 0..8)
// Beyond index 8, skip so dhash gets exactly 9 pixels → 8 comparisons per row
wire sample_col = (col_cnt == expected_col) && (out_col_idx <= 4'd8);

always @(posedge clk or posedge reset) begin
    if (reset) begin
        row_cnt     <= 7'b0;
        col_cnt     <= 7'b0;
        out_col_idx <= 4'b0;
        out_pixel   <= 8'b0;
        out_valid   <= 1'b0;
        out_row     <= 3'b0;
        out_col     <= 4'b0;
    end
    else if (valid) begin

        // ---- output ----
        if (sample_row && sample_col) begin
            out_pixel <= pixel_in;
            out_row   <= row_cnt[6:4];
            out_col   <= out_col_idx;
            out_valid <= 1'b1;
        end
        else begin
            out_valid <= 1'b0;
        end

        // ---- out_col_idx ----
        // Reset at end of row; only increment if below cap (< 8, not <= 8)
        // so it stops AT 8 and waits for row-end reset
        if (col_cnt == 7'd127) begin
            out_col_idx <= 4'b0;
        end
        else if (sample_col && out_col_idx < 4'd8) begin
            out_col_idx <= out_col_idx + 1;
        end

        // ---- row / col counters ----
        if (col_cnt == 7'd127) begin
            col_cnt <= 7'b0;
            if (row_cnt == 7'd127)
                row_cnt <= 7'b0;
            else
                row_cnt <= row_cnt + 1;
        end
        else begin
            col_cnt <= col_cnt + 1;
        end

    end
end

endmodule
