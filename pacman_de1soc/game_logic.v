// game_logic.v
// Complete Pac-Man game state: Pac-Man, two ghosts, pellets, score, lives.
//
// Coordinates: tile (x, y), x = 0..27, y = 0..29.  Direction codes:
//   0 = up (y-1)   1 = left (x-1)   2 = down (y+1)   3 = right (x+1)
//
// Everything advances only on frame_tick (one pulse per video frame, 60 Hz).
// A master counter `mc` runs 0..39 during play.  Each character moves on its
// own frames, so only ONE character moves per frame:
//     Pac-Man  mc = 0, 8, 16, 24, 32     (5 moves per 40 frames = 7.5 tiles/s)
//     Ghost 0  mc = 3, 13, 23, 33        (4 moves per 40 frames = 6.0 tiles/s)
//     Ghost 1  mc = 7, 17, 27, 37        (4 moves per 40 frames = 6.0 tiles/s)
// Because moves never happen on the same frame, characters can never swap
// places without being on the same tile for a moment, so a simple
// "same tile" test catches every collision.
//
// Ghost behaviour:
//   Ghost 0: chases Pac-Man (shortest straight-line step) 75% of the time,
//            takes a random turn 25% of the time.
//   Ghost 1: takes a random turn 75% of the time, chases 25% of the time.
//   Neither ghost reverses unless it is in a dead end.

module game_logic (
    input             clk,          // 50 MHz
    input             rst,          // synchronous reset (SW8 flip or power-up)
    input             enable,       // 1 = game powered on (SW9); 0 = frozen
    input             frame_tick,   // one pulse per video frame
    input      [1:0]  want_dir,     // direction requested by the buttons
    input             has_dir,      // a button has been pressed since reset

    output reg [4:0]  pac_x,
    output reg [4:0]  pac_y,
    output reg [1:0]  pac_dir,      // direction Pac-Man faces
    output reg        mouth,        // 1 = mouth open (animation)
    output reg [4:0]  g0_x,
    output reg [4:0]  g0_y,
    output reg [4:0]  g1_x,
    output reg [4:0]  g1_y,
    output reg [839:0] pellets,     // bit (y*28+x) = 1 while a pellet is there
    output reg [13:0] score,        // 0..9999
    output reg [1:0]  lives,        // 0..3
    output reg [2:0]  state
);

    `include "maze_data.vh"

    // ------------------------------------------------------------------
    // States
    // ------------------------------------------------------------------
    localparam [2:0] S_READY = 3'd0,   // short pause before play starts
                     S_PLAY  = 3'd1,
                     S_DEAD  = 3'd2,   // caught by a ghost: short pause
                     S_WIN   = 3'd3,   // all pellets eaten
                     S_OVER  = 3'd4;   // out of lives

    localparam [7:0] READY_FRAMES = 8'd120;   // 2 seconds
    localparam [7:0] DEAD_FRAMES  = 8'd75;    // 1.25 seconds

    // ------------------------------------------------------------------
    // Helper functions
    // ------------------------------------------------------------------
    function [9:0] pidx;                   // tile -> bit index
        input [4:0] x;
        input [4:0] y;
        begin
            pidx = y * 28 + x;
        end
    endfunction

    function is_wall;
        input [4:0] x;
        input [4:0] y;
        begin
            is_wall = WALLS[y * 28 + x];
        end
    endfunction

    function [4:0] step_x;                 // x after one move in direction d
        input [4:0] x;
        input [1:0] d;
        begin
            case (d)
                2'd1:    step_x = x - 5'd1;
                2'd3:    step_x = x + 5'd1;
                default: step_x = x;
            endcase
        end
    endfunction

    function [4:0] step_y;
        input [4:0] y;
        input [1:0] d;
        begin
            case (d)
                2'd0:    step_y = y - 5'd1;
                2'd2:    step_y = y + 5'd1;
                default: step_y = y;
            endcase
        end
    endfunction

    function can_move;                     // 1 if the next tile is not a wall
        input [4:0] x;
        input [4:0] y;
        input [1:0] d;
        begin
            can_move = ~is_wall(step_x(x, d), step_y(y, d));
        end
    endfunction

    function [4:0] absdiff;
        input [4:0] a;
        input [4:0] b;
        begin
            absdiff = (a > b) ? (a - b) : (b - a);
        end
    endfunction

    // Choose a ghost's next direction.
    //   chase = 1: take the open direction that gets closest to the target
    //   chase = 0: take a pseudo-random open direction
    function [1:0] ghost_next;
        input [4:0] x;
        input [4:0] y;
        input [1:0] d;                     // current direction
        input [4:0] tx;                    // target tile (Pac-Man)
        input [4:0] ty;
        input       chase;
        input [1:0] rnd;
        reg  [3:0]  ok;
        reg  [1:0]  rev;
        reg  [2:0]  i;
        reg  [1:0]  c;
        reg  [1:0]  bestd;
        reg  [6:0]  best;
        reg  [6:0]  dst;
        reg         found;
        begin
            rev = d ^ 2'b10;
            for (i = 0; i < 4; i = i + 1)
                ok[i] = can_move(x, y, i[1:0]) && (i[1:0] != rev);
            if (ok == 4'b0000)
                ok[rev] = can_move(x, y, rev);       // dead end: allow reverse

            bestd = d;
            best  = 7'd127;
            found = 1'b0;
            if (chase) begin
                for (i = 0; i < 4; i = i + 1) begin
                    if (ok[i]) begin
                        dst = absdiff(step_x(x, i[1:0]), tx) +
                               absdiff(step_y(y, i[1:0]), ty);
                        if (dst < best) begin
                            best  = dst;
                            bestd = i[1:0];
                        end
                    end
                end
            end else begin
                for (i = 0; i < 4; i = i + 1) begin
                    c = rnd + i[1:0];
                    if (!found && ok[c]) begin
                        found = 1'b1;
                        bestd = c;
                    end
                end
            end
            ghost_next = bestd;
        end
    endfunction

    // ------------------------------------------------------------------
    // Registers
    // ------------------------------------------------------------------
    reg [5:0]  mc      = 6'd0;       // master frame counter 0..39
    reg [7:0]  timer   = 8'd0;       // pause timer (READY / DEAD)
    reg [3:0]  anim    = 4'd0;       // mouth animation counter
    reg        moving  = 1'b0;
    reg [1:0]  cur_dir = 2'd1;
    reg [1:0]  g0_dir  = 2'd1;
    reg [1:0]  g1_dir  = 2'd3;
    reg [8:0]  left    = 9'd0;       // pellets remaining
    reg [7:0]  lfsr    = 8'hA5;      // pseudo-random numbers for the ghosts

    always @(posedge clk)
        lfsr <= {lfsr[6:0], lfsr[7] ^ lfsr[5] ^ lfsr[4] ^ lfsr[3]};

    // ------------------------------------------------------------------
    // Combinational look-ahead used by the clocked block
    // ------------------------------------------------------------------
    // Pac-Man
    wire        want_ok = has_dir && can_move(pac_x, pac_y, want_dir);
    wire        cur_ok  = moving  && can_move(pac_x, pac_y, cur_dir);
    wire [1:0]  p_dir   = want_ok ? want_dir : cur_dir;
    wire        p_go    = want_ok | cur_ok;
    wire [4:0]  p_nx    = step_x(pac_x, p_dir);
    wire [4:0]  p_ny    = step_y(pac_y, p_dir);
    wire        p_eat   = p_go && pellets[pidx(p_nx, p_ny)];
    wire        p_hit   = p_go && ((p_nx == g0_x && p_ny == g0_y) ||
                                   (p_nx == g1_x && p_ny == g1_y));

    // Ghost 0 (mostly chases)
    wire [1:0]  g0_nd = ghost_next(g0_x, g0_y, g0_dir, pac_x, pac_y,
                                   (lfsr[7:6] != 2'b00), lfsr[1:0]);
    wire [4:0]  g0_nx = step_x(g0_x, g0_nd);
    wire [4:0]  g0_ny = step_y(g0_y, g0_nd);
    wire        g0_hit = (g0_nx == pac_x) && (g0_ny == pac_y);

    // Ghost 1 (mostly random)
    wire [1:0]  g1_nd = ghost_next(g1_x, g1_y, g1_dir, pac_x, pac_y,
                                   (lfsr[7:6] == 2'b00), lfsr[3:2]);
    wire [4:0]  g1_nx = step_x(g1_x, g1_nd);
    wire [4:0]  g1_ny = step_y(g1_y, g1_nd);
    wire        g1_hit = (g1_nx == pac_x) && (g1_ny == pac_y);

    // ------------------------------------------------------------------
    // Main state machine
    // ------------------------------------------------------------------
    initial begin
        pac_x = PAC_START_X;  pac_y = PAC_START_Y;  pac_dir = 2'd1;  mouth = 1'b1;
        g0_x  = G0_START_X;   g0_y  = G0_START_Y;
        g1_x  = G1_START_X;   g1_y  = G1_START_Y;
        pellets = PELLET_INIT;
        score = 14'd0;  lives = 2'd3;  state = S_READY;
    end

    always @(posedge clk) begin
        if (rst) begin
            pac_x   <= PAC_START_X;  pac_y <= PAC_START_Y;  pac_dir <= 2'd1;
            g0_x    <= G0_START_X;   g0_y  <= G0_START_Y;
            g1_x    <= G1_START_X;   g1_y  <= G1_START_Y;
            g0_dir  <= 2'd1;         g1_dir <= 2'd3;
            pellets <= PELLET_INIT;
            left    <= TOTAL_PELLETS;
            score   <= 14'd0;
            lives   <= 2'd3;
            state   <= S_READY;
            mc      <= 6'd0;
            timer   <= 8'd0;
            anim    <= 4'd0;
            moving  <= 1'b0;
            cur_dir <= 2'd1;
            mouth   <= 1'b1;
        end else if (enable && frame_tick) begin
            anim  <= anim + 4'd1;
            mouth <= moving ? anim[2] : 1'b1;

            case (state)
                // ------------------------------------------------------
                S_READY: begin
                    if (timer == READY_FRAMES - 8'd1) begin
                        timer <= 8'd0;
                        mc    <= 6'd0;
                        state <= S_PLAY;
                    end else begin
                        timer <= timer + 8'd1;
                    end
                end

                // ------------------------------------------------------
                S_PLAY: begin
                    mc <= (mc == 6'd39) ? 6'd0 : mc + 6'd1;

                    if (mc[2:0] == 3'd0) begin                 // Pac-Man's turn
                        if (p_go) begin
                            pac_x   <= p_nx;
                            pac_y   <= p_ny;
                            pac_dir <= p_dir;
                            cur_dir <= p_dir;
                            moving  <= 1'b1;
                            if (p_eat) begin
                                pellets[pidx(p_nx, p_ny)] <= 1'b0;
                                score <= score + 14'd10;
                                left  <= left - 9'd1;
                            end
                            if (p_eat && left == 9'd1) begin
                                state <= S_WIN;          // last pellet wins, even on a ghost
                            end else if (p_hit) begin
                                timer <= 8'd0;
                                state <= S_DEAD;
                            end
                        end else begin
                            moving <= 1'b0;                     // blocked: stop
                        end
                    end
                    else if (mc == 6'd3 || mc == 6'd13 || mc == 6'd23 || mc == 6'd33) begin
                        g0_x   <= g0_nx;                        // ghost 0's turn
                        g0_y   <= g0_ny;
                        g0_dir <= g0_nd;
                        if (g0_hit) begin
                            timer <= 8'd0;
                            state <= S_DEAD;
                        end
                    end
                    else if (mc == 6'd7 || mc == 6'd17 || mc == 6'd27 || mc == 6'd37) begin
                        g1_x   <= g1_nx;                        // ghost 1's turn
                        g1_y   <= g1_ny;
                        g1_dir <= g1_nd;
                        if (g1_hit) begin
                            timer <= 8'd0;
                            state <= S_DEAD;
                        end
                    end
                end

                // ------------------------------------------------------
                S_DEAD: begin
                    if (timer == DEAD_FRAMES - 8'd1) begin
                        timer <= 8'd0;
                        if (lives == 2'd1) begin
                            lives <= 2'd0;
                            state <= S_OVER;
                        end else begin
                            lives   <= lives - 2'd1;
                            pac_x   <= PAC_START_X;  pac_y <= PAC_START_Y;
                            pac_dir <= 2'd1;
                            g0_x    <= G0_START_X;   g0_y  <= G0_START_Y;
                            g1_x    <= G1_START_X;   g1_y  <= G1_START_Y;
                            g0_dir  <= 2'd1;         g1_dir <= 2'd3;
                            moving  <= 1'b0;
                            cur_dir <= 2'd1;
                            mc      <= 6'd0;
                            state   <= S_READY;
                        end
                    end else begin
                        timer <= timer + 8'd1;
                    end
                end

                // ------------------------------------------------------
                default: begin
                    // S_WIN and S_OVER: frozen until the reset switch is flipped.
                end
            endcase
        end
    end

endmodule
