// tb_game_logic.v
// ModelSim testbench for game_logic.v (needs maze_data.vh in the same folder).
//   vlog game_logic.v tb_game_logic.v
//   vsim -c tb_game_logic -do "run -all; quit"
//
// frame_tick is pulsed every 4 clocks here so the test runs quickly.
// Checks:
//   1. after reset: score 0, lives 3, state READY, Pac-Man on its start tile
//   2. Pac-Man never stands inside a wall
//   3. the score is always 10 x (pellets eaten)
//   4. while Pac-Man keeps pushing left, the score goes up
//   5. the game ends by running out of lives or by winning

`timescale 1ns/1ps

module tb_game_logic;

    reg         clk = 1'b0;
    reg         rst = 1'b1;
    reg         enable = 1'b1;
    reg         frame_tick = 1'b0;
    reg  [1:0]  want_dir = 2'd1;
    reg         has_dir = 1'b0;

    wire [4:0]  pac_x, pac_y, g0_x, g0_y, g1_x, g1_y;
    wire [1:0]  pac_dir, lives;
    wire        mouth;
    wire [839:0] pellets;
    wire [13:0] score;
    wire [2:0]  state;

    game_logic dut (
        .clk(clk), .rst(rst), .enable(enable), .frame_tick(frame_tick),
        .want_dir(want_dir), .has_dir(has_dir),
        .pac_x(pac_x), .pac_y(pac_y), .pac_dir(pac_dir), .mouth(mouth),
        .g0_x(g0_x), .g0_y(g0_y), .g1_x(g1_x), .g1_y(g1_y),
        .pellets(pellets), .score(score), .lives(lives), .state(state)
    );

    always #10 clk = ~clk;                       // 50 MHz

    // frame_tick: one-clock pulse every 4 clocks
    reg [1:0] div = 2'd0;
    always @(posedge clk) begin
        div <= div + 2'd1;
        frame_tick <= (div == 2'd3);
    end

    // wall lookup copied from the design (same include file)
    `include "maze_data.vh"
    function wall_at;
        input [4:0] x;
        input [4:0] y;
        begin
            wall_at = WALLS[y * 28 + x];
        end
    endfunction

    integer errors = 0;
    integer i, eaten;
    integer frames = 0;
    reg [1:0] seq_dir;

    always @(posedge clk) begin
        if (!rst && frame_tick) frames <= frames + 1;
        if (!rst && wall_at(pac_x, pac_y)) begin
            errors = errors + 1;
            $display("FAIL: Pac-Man inside a wall at (%0d,%0d)", pac_x, pac_y);
        end
        if (!rst && wall_at(g0_x, g0_y)) begin
            errors = errors + 1;
            $display("FAIL: ghost 0 inside a wall at (%0d,%0d)", g0_x, g0_y);
        end
        if (!rst && wall_at(g1_x, g1_y)) begin
            errors = errors + 1;
            $display("FAIL: ghost 1 inside a wall at (%0d,%0d)", g1_x, g1_y);
        end
    end

    // count the pellets still on the board
    function integer count_pellets;
        input [839:0] p;
        integer k;
        begin
            count_pellets = 0;
            for (k = 0; k < 840; k = k + 1)
                if (p[k]) count_pellets = count_pellets + 1;
        end
    endfunction

    initial begin
        // ---- reset ----
        repeat (10) @(posedge clk);
        rst = 1'b0;
        @(posedge clk);
        if (score !== 14'd0 || lives !== 2'd3 || state !== 3'd0 ||
            pac_x !== PAC_START_X || pac_y !== PAC_START_Y) begin
            errors = errors + 1;
            $display("FAIL: wrong state after reset");
        end else
            $display("PASS: reset state (score 0, 3 lives, READY)");

        // ---- wait for READY to finish (120 frames), then push left ----
        has_dir = 1'b1;
        want_dir = 2'd1;
        repeat (4 * 200) @(posedge clk);
        if (score == 14'd0) begin
            errors = errors + 1;
            $display("FAIL: score did not increase while pushing left");
        end else
            $display("PASS: score is %0d after pushing left", score);

        // ---- mash directions until the game ends ----
        for (i = 0; i < 200000 && state != 3'd3 && state != 3'd4; i = i + 1) begin
            if (i % 40 == 0) begin
                seq_dir = (i / 40) % 4;
                want_dir = seq_dir;
            end
            @(posedge clk);
            eaten = 276 - count_pellets(pellets);
            if (score != 10 * eaten) begin
                errors = errors + 1;
                $display("FAIL: score %0d but %0d pellets eaten", score, eaten);
                i = 200000;
            end
        end

        if (state == 3'd4 && lives == 2'd0)
            $display("PASS: game over reached with 0 lives, score %0d", score);
        else if (state == 3'd3)
            $display("PASS: win reached, score %0d", score);
        else begin
            errors = errors + 1;
            $display("FAIL: game did not end (state %0d, lives %0d)", state, lives);
        end

        // ---- power switch freezes the game ----
        rst = 1'b1; repeat (3) @(posedge clk); rst = 1'b0;
        has_dir = 1'b1;
        repeat (4 * 200) @(posedge clk);
        enable = 1'b0;
        i = pac_x * 32 + pac_y;
        repeat (4 * 100) @(posedge clk);
        if (i != pac_x * 32 + pac_y) begin
            errors = errors + 1;
            $display("FAIL: Pac-Man moved while power was off");
        end else
            $display("PASS: game frozen while power is off");

        if (errors == 0) $display("ALL TESTS PASSED");
        else             $display("%0d TEST(S) FAILED", errors);
        $finish;
    end

endmodule
