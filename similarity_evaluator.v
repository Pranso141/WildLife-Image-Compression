// ============================================================
// similarity_evaluator.v
// Maps Hamming distance to Round 3 specific classifications.
// ============================================================
`timescale 1ns/1ps

module similarity_evaluator (
    input  [6:0] distance,        // Hamming distance from popcount64
    input  [6:0] sim_thresh,      // Threshold for "Similar" (e.g. 10)
    output       identical,
    output       similar,
    output       different
);

    // Exact match
    assign identical = (distance == 7'd0);
    
    // Minor differences (noise, compression, slight lighting shifts)
    assign similar   = (distance > 7'd0) && (distance <= sim_thresh);
    
    // Completely different images
    assign different = (distance >  sim_thresh);

endmodule