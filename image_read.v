// ============================================================
// image_read.v
// FSM waits for explicit 'start' pulse before streaming.
// This ensures tb can load img_mem via $readmemh first.
// ============================================================
`timescale 1ns/1ps

module image_read #(
    parameter WIDTH          = 256,
    parameter HEIGHT         = 256,
    parameter INFILE         = "input.hex",
    parameter START_UP_DELAY = 10,
    parameter HSYNC_DELAY    = 5
)(
    input  wire        clk,
    input  wire        rst_n,
    input  wire        start,       // <-- pulse this AFTER loading img_mem

    output reg         vsync,
    output reg         hsync,
    output reg  [23:0] pixel_rgb,
    output reg         pixel_valid,
    output wire        ctrl_done
);
    localparam TOTAL = WIDTH * HEIGHT;

    localparam ST_IDLE  = 2'd0,
               ST_VSYNC = 2'd1,
               ST_HSYNC = 2'd2,
               ST_DATA  = 2'd3;

    reg [1:0]  cstate, nstate;

    reg [23:0] img_mem [0:TOTAL-1];
    initial $readmemh(INFILE, img_mem);

    reg [8:0]  vsync_cnt, hsync_cnt;
    reg [9:0]  col, row;
    reg [18:0] data_count;

    wire ctrl_vsync_run = (cstate == ST_VSYNC);
    wire ctrl_hsync_run = (cstate == ST_HSYNC);
    wire ctrl_data_run  = (cstate == ST_DATA);

    assign ctrl_done = (data_count == TOTAL - 1) && ctrl_data_run;

    // State register
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) cstate <= ST_IDLE;
        else        cstate <= nstate;
    end

    // Next-state: IDLE waits for start pulse
    always @(*) begin
        case (cstate)
            ST_IDLE:  nstate = start    ? ST_VSYNC : ST_IDLE;  // waits here
            ST_VSYNC: nstate = (vsync_cnt == START_UP_DELAY) ? ST_HSYNC : ST_VSYNC;
            ST_HSYNC: nstate = (hsync_cnt == HSYNC_DELAY)    ? ST_DATA  : ST_HSYNC;
            ST_DATA: begin
                if (ctrl_done)       nstate = ST_IDLE;
                else if (col == WIDTH - 1) nstate = ST_HSYNC;
                else                 nstate = ST_DATA;
            end
            default: nstate = ST_IDLE;
        endcase
    end

    // Counters
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            vsync_cnt  <= 0; hsync_cnt  <= 0;
            col <= 0; row <= 0; data_count <= 0;
        end else begin
            vsync_cnt <= ctrl_vsync_run ? vsync_cnt + 1 : 0;
            hsync_cnt <= ctrl_hsync_run ? hsync_cnt + 1 : 0;

            if (ctrl_data_run) begin
                data_count <= data_count + 1;
                if (col == WIDTH - 1) begin
                    col <= 0;
                    row <= row + 1;
                end else
                    col <= col + 1;
            end
        end
    end

    // Output
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            vsync <= 0; hsync <= 0;
            pixel_rgb <= 0; pixel_valid <= 0;
        end else begin
            vsync       <= ctrl_vsync_run;
            hsync       <= ctrl_data_run;
            pixel_valid <= ctrl_data_run;
            pixel_rgb   <= ctrl_data_run ? img_mem[row * WIDTH + col] : 24'd0;
        end
    end
endmodule