// ============================================================
//  motion_detect.v
//  Dual-threshold scene analysis on Hamming distance.
//
//  Outputs three mutually-exclusive status bits:
//    no_motion      : distance <= local_thresh   (static scene)
//    local_motion   : local_thresh < distance <= scene_thresh
//    scene_change   : distance > scene_thresh    (global shift)
//
//  Both thresholds are runtime inputs; no recompile required.
//  Fully combinational: zero register cost.
// ============================================================

module motion_detect (
    input  [6:0] distance,        // Hamming distance from popcount64
    input  [6:0] local_thresh,    // e.g. 10  -> minor movement
    input  [6:0] scene_thresh,    // e.g. 30  -> major scene change
    output       no_motion,
    output       local_motion,
    output       scene_change
);

    assign no_motion    = (distance <= local_thresh);
    assign scene_change = (distance >  scene_thresh);
    assign local_motion = ~no_motion & ~scene_change;

endmodule
