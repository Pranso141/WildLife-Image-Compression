module threshold_check (

    input [6:0] distance,
    input [6:0] threshold,

    output duplicate

);

assign duplicate = (distance <= threshold);

endmodule
