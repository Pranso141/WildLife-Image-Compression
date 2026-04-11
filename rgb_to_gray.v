module rgb_to_gray (
    input  [23:0] pixel_rgb,
    output [7:0]  pixel_gray
);

wire [7:0] R;
wire [7:0] G;
wire [7:0] B;

assign R = pixel_rgb[23:16];
assign G = pixel_rgb[15:8];
assign B = pixel_rgb[7:0];

// Approximate grayscale conversion
assign pixel_gray =
       (R >> 2)
     + (G >> 1)
     + (B >> 3);

endmodule 
