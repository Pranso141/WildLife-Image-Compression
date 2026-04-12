`timescale 1ns/1ps
module night_vision #(
    parameter BLACK_POINT = 2,
    parameter WHITE_POINT = 28
)(
    input  wire        clk,
    input  wire        rst_n,
    input  wire        valid_in,
    input  wire [7:0]  r_in,
    input  wire [7:0]  g_in,
    input  wire [7:0]  b_in,
    output reg  [7:0]  r_out,
    output reg  [7:0]  g_out,
    output reg  [7:0]  b_out,
    output reg         valid_out
);
    (* rom_style = "distributed" *)
    reg [7:0] gamma_lut [0:31];

    function integer isqrt;
        input integer n;
        integer r, b;
        begin
            r = 0; b = 1 << 14;
            while (b > n) b = b >> 2;
            while (b > 0) begin
                if (n >= r + b) begin n = n - r - b; r = (r >> 1) + b; end
                else r = r >> 1;
                b = b >> 2;
            end
            isqrt = r;
        end
    endfunction

    function integer clamp;
        input integer x, lo, hi;
        begin
            if      (x < lo) clamp = lo;
            else if (x > hi) clamp = hi;
            else             clamp = x;
        end
    endfunction

    integer lut_idx, norm, range;
    initial begin
        range = WHITE_POINT - BLACK_POINT;
        for (lut_idx = 0; lut_idx < 32; lut_idx = lut_idx + 1) begin
            if (lut_idx <= BLACK_POINT) begin
                gamma_lut[lut_idx] = 8'd0;
            end else if (lut_idx >= WHITE_POINT) begin
                gamma_lut[lut_idx] = 8'd255;
            end else begin
                norm = ((lut_idx - BLACK_POINT) * 16384) / range;
                gamma_lut[lut_idx] = clamp((255 * isqrt(norm)) / 128, 0, 255);
            end
        end
    end

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            r_out     <= 8'd0;
            g_out     <= 8'd0;
            b_out     <= 8'd0;
            valid_out <= 1'b0;
        end else begin
            r_out     <= gamma_lut[r_in[7:3]]; // was: {2'b00, r_in[7:2]} - attenuated only

            g_out     <= gamma_lut[g_in[7:3]]; // unchanged

            b_out     <= gamma_lut[b_in[7:3]]; // was: {3'b000, b_in[7:3]} - attenuated only

            valid_out <= valid_in;
        end
    end
endmodule