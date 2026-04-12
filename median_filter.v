// ============================================================
// median_filter.v  -  3x3 Median Filter
// FIXED: Replaced slow Bubble Sort with ultra-fast Min-Max Network
// ============================================================
`timescale 1ns/1ps

module median_filter #(
    parameter IMAGE_WIDTH = 256
)(
    input             clk,
    input             rst_n,
    input             valid,
    input      [7:0]  pixel_in,
    output reg [7:0]  pixel_out,
    output reg        out_valid
);
    localparam FILL_NEEDED = IMAGE_WIDTH * 2 + 2;

    reg [15:0] col, col_d1;
    reg [12:0] fill_cnt;
    
    reg val_d1, val_d2;
    reg [7:0] p_in_d1, p_in_d2;
    reg [7:0] l1_out_d1;
wire [7:0] l1_out, l2_out;
    bram #(.DATA_WIDTH(8), .DEPTH(IMAGE_WIDTH)) lb1 (.clk(clk), .write_en(valid), .address(col), .data_in(pixel_in), .data_out(l1_out));
    bram #(.DATA_WIDTH(8), .DEPTH(IMAGE_WIDTH)) lb2 (.clk(clk), .write_en(val_d1), .address(col_d1), .data_in(l1_out), .data_out(l2_out));

    reg [7:0] win [0:2][0:2];
    integer i, j;
    
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            col <= 0; col_d1 <= 0; fill_cnt <= 0;
            val_d1 <= 0; val_d2 <= 0;
            p_in_d1 <= 0; p_in_d2 <= 0; l1_out_d1 <= 0;
        end else begin
            val_d1 <= valid;
            val_d2 <= val_d1;
            if (valid) begin
                col <= (col == IMAGE_WIDTH - 1) ? 0 : col + 1;
                p_in_d1 <= pixel_in;
            end
            if (val_d1) begin
                col_d1 <= col;
                p_in_d2 <= p_in_d1; 
                l1_out_d1 <= l1_out; 
            end
        end
    end

    
    // Fast 3-element sorting network (Outputs: {High, Mid, Low})
    function [23:0] sort3;
        input [7:0] a, b, c;
        reg [7:0] h, m, l;
        begin
            if (a >= b && a >= c) begin
                h = a;
                if (b >= c) begin m = b; l = c; end else begin m = c; l = b; end
            end else if (b >= a && b >= c) begin
                h = b;
                if (a >= c) begin m = a; l = c; end else begin m = c; l = a; end
            end else begin
                h = c;
                if (a >= b) begin m = a; l = b; end else begin m = b; l = a; end
            end
            sort3 = {h, m, l};
        end
    endfunction

    // Hardware-optimized 9-element median calculation
    wire [23:0] s_r0 = sort3(win[0][0], win[0][1], win[0][2]);
    wire [23:0] s_r1 = sort3(win[1][0], win[1][1], win[1][2]);
    wire [23:0] s_r2 = sort3(win[2][0], win[2][1], win[2][2]);

    wire [23:0] maxs = sort3(s_r0[23:16], s_r1[23:16], s_r2[23:16]);
    wire [23:0] meds = sort3(s_r0[15:8],  s_r1[15:8],  s_r2[15:8]);
    wire [23:0] mins = sort3(s_r0[7:0],   s_r1[7:0],   s_r2[7:0]);

    // The true median is the Median of ( Min of Maxes, Med of Meds, Max of Mins )
    wire [23:0] final_sort = sort3(maxs[7:0], meds[15:8], mins[23:16]);
    wire [7:0]  true_median = final_sort[15:8];

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            for(i=0; i<3; i=i+1) for(j=0; j<3; j=j+1) win[i][j] <= 0;
            pixel_out <= 0; out_valid <= 0;
        end else if (val_d2) begin
            if (fill_cnt < FILL_NEEDED) fill_cnt <= fill_cnt + 1;

            win[0][2] <= win[0][1]; win[0][1] <= win[0][0]; win[0][0] <= l2_out;
            win[1][2] <= win[1][1]; win[1][1] <= win[1][0]; win[1][0] <= l1_out_d1;
            win[2][2] <= win[2][1]; win[2][1] <= win[2][0]; win[2][0] <= p_in_d2;

            pixel_out <= true_median;
            out_valid <= (fill_cnt >= FILL_NEEDED); 
        end else begin
            out_valid <= 0;
        end
    end
endmodule