// score_display.v
// Shows a 0..9999 score on HEX3..HEX0 (HEX0 = ones digit).
// Converts binary to decimal digits, then to 7-segment patterns.
// Leading zeros are blanked, except the ones digit (so 0 shows as "0").

module score_display (
    input  [13:0] score,
    output [6:0]  hex0,
    output [6:0]  hex1,
    output [6:0]  hex2,
    output [6:0]  hex3
);

    // Binary -> 4 BCD digits using the double-dabble algorithm.
    // Written as a combinational loop; the synthesizer unrolls it.
    reg [15:0] bcd;
    reg [13:0] shift;
    integer i;

    always @* begin
        bcd   = 16'd0;
        shift = score;
        for (i = 0; i < 14; i = i + 1) begin
            // Add 3 to any digit that is 5 or more
            if (bcd[3:0]   >= 5) bcd[3:0]   = bcd[3:0]   + 4'd3;
            if (bcd[7:4]   >= 5) bcd[7:4]   = bcd[7:4]   + 4'd3;
            if (bcd[11:8]  >= 5) bcd[11:8]  = bcd[11:8]  + 4'd3;
            if (bcd[15:12] >= 5) bcd[15:12] = bcd[15:12] + 4'd3;
            // Shift left, bringing in the next bit of the score
            bcd   = {bcd[14:0], shift[13]};
            shift = {shift[12:0], 1'b0};
        end
    end

    wire [3:0] d0 = bcd[3:0];
    wire [3:0] d1 = bcd[7:4];
    wire [3:0] d2 = bcd[11:8];
    wire [3:0] d3 = bcd[15:12];

    // Blank leading zeros
    wire blank3 = (d3 == 0);
    wire blank2 = blank3 && (d2 == 0);
    wire blank1 = blank2 && (d1 == 0);

    wire [6:0] seg0, seg1, seg2, seg3;
    hex7seg u0 (.digit(d0), .seg(seg0));
    hex7seg u1 (.digit(d1), .seg(seg1));
    hex7seg u2 (.digit(d2), .seg(seg2));
    hex7seg u3 (.digit(d3), .seg(seg3));

    assign hex0 = seg0;
    assign hex1 = blank1 ? 7'b111_1111 : seg1;
    assign hex2 = blank2 ? 7'b111_1111 : seg2;
    assign hex3 = blank3 ? 7'b111_1111 : seg3;

endmodule
