// renderer.v
// Chooses the color of the current pixel (purely combinational).
//
// Screen: 640x480.  The maze is 28x30 tiles of 16x16 pixels = 448x480, centered,
// so it starts at screen tile column 6 (x = 96) and ends at x = 543.
// The black margins left and right of the maze show the remaining lives as
// small Pac-Man icons (left margin).
//
// Layers, highest priority first:
//   Pac-Man / ghosts  >  pellets  >  walls  >  background
// Wall outlines turn green when the game is won and red when it is over.

module renderer (
    input             active,       // inside the visible area
    input             power,        // SW9: 0 = screen off (black)
    input      [9:0]  x,
    input      [9:0]  y,
    input      [4:0]  pac_x,
    input      [4:0]  pac_y,
    input      [1:0]  pac_dir,
    input             mouth,
    input      [4:0]  g0_x,
    input      [4:0]  g0_y,
    input      [4:0]  g1_x,
    input      [4:0]  g1_y,
    input      [839:0] pellets,
    input      [1:0]  lives,
    input      [2:0]  state,
    output reg [7:0]  r,
    output reg [7:0]  g,
    output reg [7:0]  b
);

    `include "maze_data.vh"

    localparam [2:0] S_DEAD = 3'd2, S_WIN = 3'd3, S_OVER = 3'd4;

    // ------------------------------------------------------------------
    // Pixel -> tile
    // ------------------------------------------------------------------
    wire [5:0] sx   = x[9:4];                 // screen tile column 0..39
    wire [4:0] my   = y[8:4];                 // maze row 0..29 (same as screen row)
    wire [3:0] px   = x[3:0];                 // pixel inside the tile
    wire [3:0] py   = y[3:0];
    wire [5:0] mx6  = sx - 6'd6;
    wire [4:0] mx   = mx6[4:0];
    wire       in_maze = (sx >= 6'd6) && (sx < 6'd34);

    // ------------------------------------------------------------------
    // Maze look-ups
    // ------------------------------------------------------------------
    // Wall test with bounds check: anything outside the maze counts as wall.
    function wall_at;
        input [5:0] xx;
        input [5:0] yy;
        begin
            if (xx >= 6'd28 || yy >= 6'd30) wall_at = 1'b1;
            else                            wall_at = WALLS[yy * 28 + xx];
        end
    endfunction

    wire [5:0] cx = {1'b0, mx};
    wire [5:0] cy = {1'b0, my};
    wire [5:0] xl = cx - 6'd1;                // wraps to 63 (= outside) at 0
    wire [5:0] xr = cx + 6'd1;
    wire [5:0] yu = cy - 6'd1;
    wire [5:0] yd = cy + 6'd1;

    wire w_c  = wall_at(cx, cy);
    wire w_u  = wall_at(cx, yu);
    wire w_d  = wall_at(cx, yd);
    wire w_l  = wall_at(xl, cy);
    wire w_r  = wall_at(xr, cy);
    wire w_ul = wall_at(xl, yu);
    wire w_ur = wall_at(xr, yu);
    wire w_dl = wall_at(xl, yd);
    wire w_dr = wall_at(xr, yd);

    // A wall tile is drawn as a 3-pixel outline on every side that faces an
    // open tile (plus the inside corners), so corridors look hollow.
    wire edge_u  = !w_u && (py <= 4'd2);
    wire edge_d  = !w_d && (py >= 4'd13);
    wire edge_l  = !w_l && (px <= 4'd2);
    wire edge_r  = !w_r && (px >= 4'd13);
    wire corn_ul = !w_ul && (px <= 4'd2)  && (py <= 4'd2);
    wire corn_ur = !w_ur && (px >= 4'd13) && (py <= 4'd2);
    wire corn_dl = !w_dl && (px <= 4'd2)  && (py >= 4'd13);
    wire corn_dr = !w_dr && (px >= 4'd13) && (py >= 4'd13);
    wire wall_px = in_maze && w_c &&
                   (edge_u | edge_d | edge_l | edge_r |
                    corn_ul | corn_ur | corn_dl | corn_dr);

    // Pellet: a 4x4 dot in the middle of the tile.
    wire pellet_px = in_maze && !w_c && pellets[my * 28 + mx] &&
                     (px >= 4'd6) && (px <= 4'd9) &&
                     (py >= 4'd6) && (py <= 4'd9);

    // ------------------------------------------------------------------
    // Sprite shapes.  Coordinates inside a tile are doubled and re-centered
    // so the middle is between pixels 7 and 8:  |2*p - 15| = 1,3,...,15.
    // ------------------------------------------------------------------
    // |dx|, |dy| and the sign of each (sign = 1 means right / down of center)
    function [3:0] absc;
        input [3:0] p;
        begin
            absc = {p[3] ? p[2:0] : ~p[2:0], 1'b1};
        end
    endfunction

    // Pac-Man: a disc with a wedge-shaped mouth facing `dir`.
    function pac_shape;
        input [3:0] ppx;
        input [3:0] ppy;
        input [1:0] dir;
        input       open;
        reg  [3:0]  ax, ay;
        reg  [8:0]  d2;
        reg         in_mouth;
        begin
            ax = absc(ppx);
            ay = absc(ppy);
            d2 = ax * ax + ay * ay;
            case (dir)
                2'd0:    in_mouth = !ppy[3] && (ax < ay);   // up
                2'd1:    in_mouth = !ppx[3] && (ay < ax);   // left
                2'd2:    in_mouth =  ppy[3] && (ax < ay);   // down
                default: in_mouth =  ppx[3] && (ay < ax);   // right
            endcase
            pac_shape = (d2 <= 9'd169) && !(open && in_mouth);
        end
    endfunction

    // Ghost body: round head, flat sides, zig-zag skirt.  eye = 1 for white
    // of the eyes, pupil = 1 for the pupils (looking toward `dir` is skipped
    // to keep it small; pupils are drawn centered).
    function ghost_body;
        input [3:0] ppx;
        input [3:0] ppy;
        reg  [3:0]  ax, ay;
        reg  [8:0]  d2;
        begin
            ax = absc(ppx);
            ay = absc(ppy);
            d2 = ax * ax + ay * ay;
            if (!ppy[3])                                   // top half: disc
                ghost_body = (d2 <= 9'd169);
            else if (ppy >= 4'd14)                         // skirt: zig-zag
                ghost_body = (ax <= 4'd13) && (ppx[1] ^ ppy[0]);
            else
                ghost_body = (ax <= 4'd13);
        end
    endfunction

    function ghost_eye;                                    // white of the eyes
        input [3:0] ppx;
        input [3:0] ppy;
        begin
            ghost_eye = (ppy >= 4'd4) && (ppy <= 4'd8) &&
                        ((ppx >= 4'd3 && ppx <= 4'd6) || (ppx >= 4'd9 && ppx <= 4'd12));
        end
    endfunction

    function ghost_pupil;
        input [3:0] ppx;
        input [3:0] ppy;
        begin
            ghost_pupil = (ppy >= 4'd6) && (ppy <= 4'd8) &&
                          ((ppx >= 4'd5 && ppx <= 4'd6) || (ppx >= 4'd11 && ppx <= 4'd12));
        end
    endfunction

    // ------------------------------------------------------------------
    // Which sprite is under this pixel?
    // ------------------------------------------------------------------
    wire on_pac = in_maze && (mx == pac_x) && (my == pac_y);
    wire on_g0  = in_maze && (mx == g0_x)  && (my == g0_y);
    wire on_g1  = in_maze && (mx == g1_x)  && (my == g1_y);

    wire pac_px = on_pac && pac_shape(px, py, pac_dir, mouth);
    wire g0_px  = on_g0  && ghost_body(px, py);
    wire g1_px  = on_g1  && ghost_body(px, py);
    wire g0_eye = on_g0  && ghost_eye(px, py);
    wire g1_eye = on_g1  && ghost_eye(px, py);
    wire g0_pup = on_g0  && ghost_pupil(px, py);
    wire g1_pup = on_g1  && ghost_pupil(px, py);

    // Remaining lives: small Pac-Man icons in the left margin (screen tile
    // column 2, rows 2, 4 and 6).
    wire icon_col = (sx == 6'd2);
    wire icon0 = icon_col && (my == 5'd2) && (lives >= 2'd1);
    wire icon1 = icon_col && (my == 5'd4) && (lives >= 2'd2);
    wire icon2 = icon_col && (my == 5'd6) && (lives >= 2'd3);
    wire icon_px = (icon0 | icon1 | icon2) && pac_shape(px, py, 2'd3, 1'b1);

    // ------------------------------------------------------------------
    // Colors
    // ------------------------------------------------------------------
    wire [23:0] wall_color = (state == S_WIN)  ? 24'h22DD22 :
                             (state == S_OVER) ? 24'hDD2222 : 24'h2121DE;
    wire [23:0] pac_color  = (state == S_DEAD) ? 24'hFF5522 : 24'hFFFF00;

    always @* begin
        if (!active || !power) begin
            {r, g, b} = 24'h000000;
        end else if (g0_pup) begin
            {r, g, b} = 24'h0000AA;                     // pupils (blue)
        end else if (g1_pup) begin
            {r, g, b} = 24'h0000AA;
        end else if (g0_eye || g1_eye) begin
            {r, g, b} = 24'hFFFFFF;                     // eye whites
        end else if (g0_px) begin
            {r, g, b} = 24'hFF0000;                     // ghost 0: red
        end else if (g1_px) begin
            {r, g, b} = 24'h00DDDD;                     // ghost 1: cyan
        end else if (pac_px || icon_px) begin
            {r, g, b} = pac_color;                      // Pac-Man: yellow
        end else if (pellet_px) begin
            {r, g, b} = 24'hFFB8AE;                     // pellet: pale pink
        end else if (wall_px) begin
            {r, g, b} = wall_color;                     // wall outline
        end else begin
            {r, g, b} = 24'h000000;                     // background
        end
    end

endmodule
