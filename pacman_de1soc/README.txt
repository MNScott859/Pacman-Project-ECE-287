PAC-MAN ON THE DE1-SoC  (Verilog, VGA, 7-segment display)
==========================================================

CONTROLS
  KEY0  up          KEY1  left        KEY2  down        KEY3  right
  SW9   power       up = game on.  down = screen black, all displays off,
                    game frozen (flip back up and it carries on).
  SW8   reset       flip it up OR down to restart the game.

DISPLAYS
  HEX3..HEX0   score (10 points per pellet, 276 pellets, max 2760)
  HEX5 / HEX4  "L" and lives left: 3, 2, 1, 0
  LEDR2..LEDR0 one LED per life left
  VGA screen   maze, pellets, Pac-Man, 2 ghosts, lives icons (left margin)
               Walls turn GREEN when you win and RED on game over.
               Flip SW8 to play again.

HOW A GAME GOES
  1. After reset there is a 2 second pause (READY).  Press a button any time
     to choose your first direction.
  2. Eat all 276 pellets to win.  Touch a ghost and you lose a life
     (Pac-Man turns orange for a moment, then everyone goes back to start).
  3. Lose all 3 lives and it is game over.
  Pac-Man keeps going in the last direction until he hits a wall; a button
  press is remembered and used at the next junction where that turn is open.

THE GHOSTS (only two)
  Red  ghost: chases Pac-Man 75% of the time, random turns 25%.
  Cyan ghost: random turns 75% of the time, chases 25%.
  Ghosts never reverse unless they hit a dead end.  They are slightly slower
  than Pac-Man (6 tiles/s vs 7.5 tiles/s).

BUILD STEPS (Quartus Prime, DE1-SoC = Cyclone V 5CSEMA5F31C6)
  1. Put all the files from this folder in one folder.
  2. Quartus: File > Open Project > pacman.qsf  (this sets the device, the file
     list, the top-level module "pacman_top" and every pin).
  3. Processing > Start Compilation.
  4. Tools > Programmer, load output_files/pacman.sof, Start.
  5. Connect a VGA monitor, flip SW9 up, flip SW8 once to start fresh.

FILES
  pacman_top.v      top level: switches, reset, clock, wiring, HEX/LED output
  vga_controller.v  640x480 @ 60 Hz timing
  input_handler.v   button synchronizer, debounce, direction register
  game_logic.v      all game rules: movement, ghosts, pellets, score, lives
  renderer.v        draws the maze, sprites, pellets and lives icons
  score_display.v   binary -> 4 decimal digits for HEX3..HEX0
  hex7seg.v         digit -> 7-segment pattern (active low)
  maze_data.vh      the maze (generated, included by game_logic and renderer)
  gen_maze.py       Python script that checks and generates maze_data.vh
  pacman.qsf        Quartus project settings and pin assignments
  pacman.sdc        timing constraint (50 MHz clock)
  tb_game_logic.v   ModelSim testbench for game_logic.v
  tb_score_display.v ModelSim testbench for the score display

TUNING (all in game_logic.v)
  Speeds:        the frame numbers in the "mc ==" tests and mc[2:0] == 0.
                 Pac-Man moves 5 times per 40 frames, each ghost 4 times.
  Pause lengths: READY_FRAMES (120) and DEAD_FRAMES (75), in frames (60 = 1 s).
  Ghost "brains": lfsr[7:6] != 2'b00 (red, chases 75%) and == 2'b00 (cyan).
  Changing the maze: edit the LEFT list in gen_maze.py (left half only, it is
                 mirrored), then run   python3 gen_maze.py maze_data.vh
                 It checks the maze (all tiles reachable, borders solid) and
                 rewrites maze_data.vh.  Keep the maze 28 x 30 tiles.
