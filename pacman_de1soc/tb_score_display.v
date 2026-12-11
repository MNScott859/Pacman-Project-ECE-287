// tb_score_display.v
// Simple ModelSim testbench: checks the score -> HEX conversion.
// Run:  vlog hex7seg.v score_display.v tb_score_display.v
//       vsim tb_score_display -do "run -all"

`timescale 1ns/1ps

module tb_score_display;

    reg  [13:0] score;
    wire [6:0]  hex0, hex1, hex2, hex3;

    score_display dut (
        .score(score), .hex0(hex0), .hex1(hex1), .hex2(hex2), .hex3(hex3)
    );

    // Expected patterns (active-low)
    localparam [6:0] Z = 7'b100_0000, ONE = 7'b111_1001, TWO = 7'b010_0100,
                     THREE = 7'b011_0000, FOUR = 7'b001_1001, OFF = 7'b111_1111;

    task check(input [13:0] s, input [6:0] e3, input [6:0] e2,
               input [6:0] e1, input [6:0] e0);
        begin
            score = s;
            #1;
            if ({hex3, hex2, hex1, hex0} === {e3, e2, e1, e0})
                $display("PASS: score %0d", s);
            else
                $display("FAIL: score %0d -> %b %b %b %b", s, hex3, hex2, hex1, hex0);
        end
    endtask

    initial begin
        check(14'd0,    OFF,   OFF,  OFF, Z);
        check(14'd10,   OFF,   OFF,  ONE, Z);
        check(14'd230,  OFF,   TWO,  THREE, Z);
        check(14'd1234, ONE,   TWO,  THREE, FOUR);
        check(14'd9999, 7'b001_0000, 7'b001_0000, 7'b001_0000, 7'b001_0000);
        $finish;
    end

endmodule
