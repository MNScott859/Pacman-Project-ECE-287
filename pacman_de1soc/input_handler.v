// input_handler.v
// Synchronizes and debounces the four active-low KEY buttons and remembers
// the most recently pressed direction.
//
//   KEY0 = up    (dir 0)
//   KEY1 = left  (dir 1)
//   KEY2 = down  (dir 2)
//   KEY3 = right (dir 3)

module input_handler (
    input            clk,        // 50 MHz
    input            rst,        // synchronous reset (clears the stored direction)
    input      [3:0] keys_n,     // KEY[3:0], active low
    output reg [1:0] dir,        // last requested direction
    output reg       dir_valid   // high once any direction has been chosen
);

    // Two-stage synchronizer: buttons are asynchronous to the clock.
    reg [3:0] s1 = 4'b0000, s2 = 4'b0000;
    always @(posedge clk) begin
        s1 <= ~keys_n;           // invert so 1 = pressed
        s2 <= s1;
    end

    // Debounce: a button must hold a new value for 5 ms (250,000 cycles).
    localparam [17:0] DEBOUNCE_MAX = 18'd250_000;

    reg  [3:0]  stable = 4'b0000;
    reg  [17:0] cnt0 = 18'd0, cnt1 = 18'd0, cnt2 = 18'd0, cnt3 = 18'd0;

    always @(posedge clk) begin
        // button 0
        if (s2[0] == stable[0]) cnt0 <= 18'd0;
        else if (cnt0 == DEBOUNCE_MAX) begin stable[0] <= s2[0]; cnt0 <= 18'd0; end
        else cnt0 <= cnt0 + 18'd1;
        // button 1
        if (s2[1] == stable[1]) cnt1 <= 18'd0;
        else if (cnt1 == DEBOUNCE_MAX) begin stable[1] <= s2[1]; cnt1 <= 18'd0; end
        else cnt1 <= cnt1 + 18'd1;
        // button 2
        if (s2[2] == stable[2]) cnt2 <= 18'd0;
        else if (cnt2 == DEBOUNCE_MAX) begin stable[2] <= s2[2]; cnt2 <= 18'd0; end
        else cnt2 <= cnt2 + 18'd1;
        // button 3
        if (s2[3] == stable[3]) cnt3 <= 18'd0;
        else if (cnt3 == DEBOUNCE_MAX) begin stable[3] <= s2[3]; cnt3 <= 18'd0; end
        else cnt3 <= cnt3 + 18'd1;
    end

    // Rising-edge detect on the debounced buttons.
    reg [3:0] stable_d = 4'b0000;
    always @(posedge clk) stable_d <= stable;
    wire [3:0] pressed = stable & ~stable_d;

    initial begin
        dir       = 2'd1;
        dir_valid = 1'b0;
    end

    always @(posedge clk) begin
        if (rst) begin
            dir       <= 2'd1;
            dir_valid <= 1'b0;
        end else begin
            if      (pressed[0]) begin dir <= 2'd0; dir_valid <= 1'b1; end  // up
            else if (pressed[1]) begin dir <= 2'd1; dir_valid <= 1'b1; end  // left
            else if (pressed[2]) begin dir <= 2'd2; dir_valid <= 1'b1; end  // down
            else if (pressed[3]) begin dir <= 2'd3; dir_valid <= 1'b1; end  // right
        end
    end

endmodule
