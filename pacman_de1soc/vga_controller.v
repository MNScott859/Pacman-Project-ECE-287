// vga_controller.v
// 640x480 @ 60 Hz timing generator (25 MHz pixel clock).
// Runs on the 50 MHz clock and advances only when pix_en is high,
// so everything stays in one clock domain.

module vga_controller (
    input        clk50,
    input        pix_en,       // high on every other 50 MHz cycle (25 MHz rate)
    input        reset,
    output       hsync,        // active low
    output       vsync,        // active low
    output       active,       // high inside the 640x480 visible area
    output [9:0] x,            // pixel column (0..639 when active)
    output [9:0] y,            // pixel row    (0..479 when active)
    output       frame_tick    // one-cycle pulse at the start of vertical blanking
);

    // Horizontal timing (pixels)
    localparam H_VISIBLE = 640;
    localparam H_FRONT   = 16;
    localparam H_SYNC    = 96;
    localparam H_BACK    = 48;
    localparam H_TOTAL   = H_VISIBLE + H_FRONT + H_SYNC + H_BACK;  // 800

    // Vertical timing (lines)
    localparam V_VISIBLE = 480;
    localparam V_FRONT   = 10;
    localparam V_SYNC    = 2;
    localparam V_BACK    = 33;
    localparam V_TOTAL   = V_VISIBLE + V_FRONT + V_SYNC + V_BACK;  // 525

    reg [9:0] h_count = 0;
    reg [9:0] v_count = 0;
    reg       tick    = 0;

    always @(posedge clk50) begin
        tick <= 1'b0;
        if (reset) begin
            h_count <= 0;
            v_count <= 0;
        end else if (pix_en) begin
            if (h_count == H_TOTAL - 1) begin
                h_count <= 0;
                if (v_count == V_TOTAL - 1)
                    v_count <= 0;
                else
                    v_count <= v_count + 1'b1;
                // Pulse once per frame, at the first line after the visible area
                if (v_count == V_VISIBLE - 1)
                    tick <= 1'b1;
            end else begin
                h_count <= h_count + 1'b1;
            end
        end
    end

    assign hsync  = ~((h_count >= H_VISIBLE + H_FRONT) &&
                      (h_count <  H_VISIBLE + H_FRONT + H_SYNC));
    assign vsync  = ~((v_count >= V_VISIBLE + V_FRONT) &&
                      (v_count <  V_VISIBLE + V_FRONT + V_SYNC));
    assign active = (h_count < H_VISIBLE) && (v_count < V_VISIBLE);
    assign x      = h_count;
    assign y      = v_count;
    assign frame_tick = tick;

endmodule
