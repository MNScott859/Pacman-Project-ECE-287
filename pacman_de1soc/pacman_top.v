// pacman_top.v
// Pac-Man for the Terasic DE1-SoC (Cyclone V 5CSEMA5F31C6), written in Verilog.
//
// Controls
//   KEY0 = up      KEY1 = left      KEY2 = down      KEY3 = right
//   SW9  = power switch  (up = game on, down = screen black / displays off / game frozen)
//   SW8  = reset         (flip it up OR down to restart the game)
//
// Outputs
//   VGA 640x480 @ 60 Hz       the game
//   HEX3..HEX0                score (0..9999)
//   HEX5 / HEX4               "L" and the number of lives left (3, 2, 1, 0)
//   LEDR2..LEDR0              one LED per life left

module pacman_top (
    input         CLOCK_50,
    input  [3:0]  KEY,
    input  [9:0]  SW,

    output [9:0]  LEDR,
    output [6:0]  HEX0,
    output [6:0]  HEX1,
    output [6:0]  HEX2,
    output [6:0]  HEX3,
    output [6:0]  HEX4,
    output [6:0]  HEX5,

    output [7:0]  VGA_R,
    output [7:0]  VGA_G,
    output [7:0]  VGA_B,
    output        VGA_CLK,
    output        VGA_BLANK_N,
    output        VGA_SYNC_N,
    output        VGA_HS,
    output        VGA_VS
);

    // ------------------------------------------------------------------
    // Power switch (SW9) and reset switch (SW8)
    // ------------------------------------------------------------------
    reg [2:0] pwr_s = 3'b000;                 // synchronizer for SW9
    always @(posedge CLOCK_50) pwr_s <= {pwr_s[1:0], SW[9]};
    wire power = pwr_s[2];

    // SW8 reset: ANY change of the switch (up or down) starts a reset that
    // lasts until the switch has been still for 10 ms.  The same counter
    // gives a clean reset at power-up (it starts non-zero).
    localparam [19:0] RST_HOLD = 20'd500_000;           // 10 ms at 50 MHz
    reg [2:0]  rst_s   = 3'b000;
    reg [19:0] rst_cnt = RST_HOLD;
    always @(posedge CLOCK_50) begin
        rst_s <= {rst_s[1:0], SW[8]};
        if (rst_s[2] ^ rst_s[1])
            rst_cnt <= RST_HOLD;
        else if (rst_cnt != 20'd0)
            rst_cnt <= rst_cnt - 20'd1;
    end
    wire rst = (rst_cnt != 20'd0);

    // ------------------------------------------------------------------
    // 25 MHz pixel clock (divide-by-2).  VGA_CLK is the DAC clock; all logic
    // stays on the 50 MHz clock and uses clk25 as an enable.
    // ------------------------------------------------------------------
    reg clk25 = 1'b0;
    always @(posedge CLOCK_50) clk25 <= ~clk25;

    assign VGA_CLK    = clk25;
    assign VGA_SYNC_N = 1'b0;                 // sync-on-green not used

    // ------------------------------------------------------------------
    // VGA timing (never reset, so the monitor keeps a stable signal)
    // ------------------------------------------------------------------
    wire [9:0] pix_x, pix_y;
    wire       hs, vs, active, frame_tick;

    vga_controller vga (
        .clk50      (CLOCK_50),
        .pix_en     (clk25),
        .reset      (1'b0),
        .hsync      (hs),
        .vsync      (vs),
        .active     (active),
        .x          (pix_x),
        .y          (pix_y),
        .frame_tick (frame_tick)
    );

    // ------------------------------------------------------------------
    // Buttons
    // ------------------------------------------------------------------
    wire [1:0] want_dir;
    wire       has_dir;

    input_handler inputs (
        .clk       (CLOCK_50),
        .rst       (rst),
        .keys_n    (KEY),
        .dir       (want_dir),
        .dir_valid (has_dir)
    );

    // ------------------------------------------------------------------
    // Game
    // ------------------------------------------------------------------
    wire [4:0]   pac_x, pac_y, g0_x, g0_y, g1_x, g1_y;
    wire [1:0]   pac_dir, lives;
    wire         mouth;
    wire [839:0] pellets;
    wire [13:0]  score;
    wire [2:0]   state;

    game_logic game (
        .clk        (CLOCK_50),
        .rst        (rst),
        .enable     (power),
        .frame_tick (frame_tick),
        .want_dir   (want_dir),
        .has_dir    (has_dir),
        .pac_x      (pac_x),
        .pac_y      (pac_y),
        .pac_dir    (pac_dir),
        .mouth      (mouth),
        .g0_x       (g0_x),
        .g0_y       (g0_y),
        .g1_x       (g1_x),
        .g1_y       (g1_y),
        .pellets    (pellets),
        .score      (score),
        .lives      (lives),
        .state      (state)
    );

    // ------------------------------------------------------------------
    // Renderer + output registers
    // The color and sync signals are registered together (once per pixel) so
    // they stay lined up with each other.
    // ------------------------------------------------------------------
    wire [7:0] r_c, g_c, b_c;

    renderer rend (
        .active  (active),
        .power   (power),
        .x       (pix_x),
        .y       (pix_y),
        .pac_x   (pac_x),
        .pac_y   (pac_y),
        .pac_dir (pac_dir),
        .mouth   (mouth),
        .g0_x    (g0_x),
        .g0_y    (g0_y),
        .g1_x    (g1_x),
        .g1_y    (g1_y),
        .pellets (pellets),
        .lives   (lives),
        .state   (state),
        .r       (r_c),
        .g       (g_c),
        .b       (b_c)
    );

    reg [7:0] r_q = 8'd0, g_q = 8'd0, b_q = 8'd0;
    reg       hs_q = 1'b1, vs_q = 1'b1, blank_q = 1'b0;

    always @(posedge CLOCK_50) begin
        if (clk25) begin
            r_q     <= r_c;
            g_q     <= g_c;
            b_q     <= b_c;
            hs_q    <= hs;
            vs_q    <= vs;
            blank_q <= active;
        end
    end

    assign VGA_R       = r_q;
    assign VGA_G       = g_q;
    assign VGA_B       = b_q;
    assign VGA_HS      = hs_q;
    assign VGA_VS      = vs_q;
    assign VGA_BLANK_N = blank_q;

    // ------------------------------------------------------------------
    // Score on HEX3..HEX0
    // ------------------------------------------------------------------
    wire [6:0] sc0, sc1, sc2, sc3;

    score_display sd (
        .score (score),
        .hex0  (sc0),
        .hex1  (sc1),
        .hex2  (sc2),
        .hex3  (sc3)
    );

    // ------------------------------------------------------------------
    // Lives on HEX5 ("L") and HEX4 (the digit)
    // ------------------------------------------------------------------
    wire [6:0] lives_digit;
    hex7seg lives_seg (.digit({2'b00, lives}), .seg(lives_digit));

    localparam [6:0] SEG_OFF = 7'b111_1111;       // active low: all segments off
    localparam [6:0] SEG_L   = 7'b100_0111;       // segments d, e, f

    // Everything on the displays turns off with the power switch.
    assign HEX0 = power ? sc0         : SEG_OFF;
    assign HEX1 = power ? sc1         : SEG_OFF;
    assign HEX2 = power ? sc2         : SEG_OFF;
    assign HEX3 = power ? sc3         : SEG_OFF;
    assign HEX4 = power ? lives_digit : SEG_OFF;
    assign HEX5 = power ? SEG_L       : SEG_OFF;

    // One LED per life left (LEDR0 = 1 life ... LEDR2 = 3 lives).
    assign LEDR = {7'b000_0000, power ? {lives >= 2'd3, lives >= 2'd2, lives >= 2'd1} : 3'b000};

endmodule
