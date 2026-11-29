`timescale 1ns / 1ps
//==============================================================================
// Traffic Signal Controller - beginner-friendly version
//
// Two pairs of lights:  NS = North/South,  EW = East/West
// Each light is 3 bits: {red, yellow, green}   (1 = lit)
//
// Normal cycle:   NS green -> NS yellow -> EW green -> EW yellow -> repeat
//
// Walk button (P_R):
//   - If a GREEN is on, it ends early and goes to yellow.
//   - If a YELLOW is on, it finishes first.
//   - Then ALL vehicle lights are RED and the walk light is ON for 15 seconds.
//     The seven-segment display counts down 15, 14, ... 1.
//   - After the walk, the OPPOSITE pair gets green.
//
// The file is split into 6 small parts, each with its own comment header.
//==============================================================================
module traffic_signal_controller #(
    parameter CLK_HZ = 100_000_000,   // board clock speed (Basys 3 = 100 MHz)
    parameter TG = 30,                // green time   (seconds)
    parameter TY = 5,                 // yellow time  (seconds)
    parameter TP = 15                 // walk time    (seconds, keep 10..19)
)(
    input        clk,                 // board clock
    input        rst,                 // reset button (1 = reset)
    input        P_R,                 // pedestrian request button
    output reg [2:0] ns_light,        // North/South {red, yellow, green}
    output reg [2:0] ew_light,        // East/West   {red, yellow, green}
    output reg       Ps,              // walk light
    output reg [6:0] seg,             // seven-segment segments (active low)
    output           dp,              // decimal point
    output reg [3:0] an               // which digit is on (active low)
);

    //--------------------------------------------------------------------------
    // The six states of the controller
    //--------------------------------------------------------------------------
    localparam NS_GREEN  = 3'd0;      // North/South green
    localparam NS_YELLOW = 3'd1;      // North/South yellow
    localparam WALK_1    = 3'd2;      // walk after NS yellow  (EW goes green next)
    localparam EW_GREEN  = 3'd3;      // East/West green
    localparam EW_YELLOW = 3'd4;      // East/West yellow
    localparam WALK_2    = 3'd5;      // walk after EW yellow  (NS goes green next)

    reg [2:0] state;                  // current state
    reg [2:0] next_state;             // state we move to on the next clock

    //--------------------------------------------------------------------------
    // PART 1: Make a 1-second pulse from the fast board clock
    //         (100 MHz clock -> count 100,000,000 clocks = 1 second)
    //--------------------------------------------------------------------------
    reg [26:0] clk_count;             // counts clock cycles
    reg        one_sec;               // goes high for ONE clock every second

    always @(posedge clk) begin
        if (rst) begin
            clk_count <= 0;
            one_sec   <= 0;
        end
        else if (clk_count == CLK_HZ - 1) begin
            clk_count <= 0;           // start counting again
            one_sec   <= 1;           // one second has passed
        end
        else begin
            clk_count <= clk_count + 1;
            one_sec   <= 0;
        end
    end

    //--------------------------------------------------------------------------
    // PART 2: Remember that the walk button was pressed
    //         Two flip-flops first, so the button can't cause timing glitches.
    //--------------------------------------------------------------------------
    reg button_sync1, button_sync2;   // cleaned-up copy of the button
    reg walk_request;                 // 1 = someone wants to walk

    always @(posedge clk) begin
        button_sync1 <= P_R;
        button_sync2 <= button_sync1;
    end

    wire in_walk = (state == WALK_1) || (state == WALK_2);

    always @(posedge clk) begin
        if (rst)
            walk_request <= 0;
        else if (in_walk)             // walking now, so the request is served
            walk_request <= 0;
        else if (button_sync2)        // button pressed: remember it
            walk_request <= 1;
    end

    //--------------------------------------------------------------------------
    // PART 3: Count the seconds spent in the current state
    //--------------------------------------------------------------------------
    reg [5:0] seconds;                // seconds since the state started
    reg [5:0] state_time;             // how long this state should last

    always @(*) begin                 // pick the time for the current state
        case (state)
            NS_GREEN, EW_GREEN:   state_time = TG;
            NS_YELLOW, EW_YELLOW: state_time = TY;
            default:              state_time = TP;   // walk states
        endcase
    end

    // time_up = this was the last second of the state
    wire time_up = one_sec && (seconds == state_time - 1);

    always @(posedge clk) begin
        if (rst || state != next_state)
            seconds <= 0;             // new state: start counting from 0
        else if (one_sec)
            seconds <= seconds + 1;
    end

    //--------------------------------------------------------------------------
    // PART 4: The state machine
    //--------------------------------------------------------------------------

    // 4a. Remember the state (changes only on the clock edge)
    always @(posedge clk) begin
        if (rst)
            state <= NS_GREEN;        // reset starts with NS green
        else
            state <= next_state;
    end

    // 4b. Decide the next state
    always @(*) begin
        next_state = state;           // default: stay where we are

        case (state)
            NS_GREEN:  if (time_up || walk_request)  next_state = NS_YELLOW;

            NS_YELLOW: if (time_up) begin
                           if (walk_request) next_state = WALK_1;
                           else              next_state = EW_GREEN;
                       end

            WALK_1:    if (time_up)  next_state = EW_GREEN;   // opposite pair

            EW_GREEN:  if (time_up || walk_request)  next_state = EW_YELLOW;

            EW_YELLOW: if (time_up) begin
                           if (walk_request) next_state = WALK_2;
                           else              next_state = NS_GREEN;
                       end

            WALK_2:    if (time_up)  next_state = NS_GREEN;   // opposite pair

            default:   next_state = NS_GREEN;
        endcase
    end

    // 4c. Set the lights for each state
    always @(*) begin
        ns_light = 3'b100;            // default: red
        ew_light = 3'b100;            // default: red
        Ps       = 0;                 // default: walk light off

        case (state)
            NS_GREEN:  ns_light = 3'b001;   // green
            NS_YELLOW: ns_light = 3'b010;   // yellow
            EW_GREEN:  ew_light = 3'b001;
            EW_YELLOW: ew_light = 3'b010;
            WALK_1, WALK_2: Ps = 1;         // everything red, walk on
        endcase
    end

    //--------------------------------------------------------------------------
    // PART 5: Work out the walk countdown number (15, 14, ... 1)
    //--------------------------------------------------------------------------
    wire [5:0] remaining = in_walk ? (TP - seconds) : 6'd0;

    reg [3:0] tens;                   // left digit  (0 or 1)
    reg [3:0] ones;                   // right digit (0 to 9)

    always @(*) begin
        if (remaining >= 10) begin
            tens = 1;
            ones = remaining - 10;
        end
        else begin
            tens = 0;
            ones = remaining;
        end
    end

    //--------------------------------------------------------------------------
    // PART 6: Show the countdown on the seven-segment display
    //         Your BCD module turns a number (0-9) into segment signals.
    //         The board has one set of segment wires shared by all digits, so
    //         we flip quickly between the two digits (about 760 times a second).
    //--------------------------------------------------------------------------
    wire [6:0] seg_ones;
    wire [6:0] seg_tens;
    BCD bcd_ones (.bcd(ones), .seg(seg_ones));
    BCD bcd_tens (.bcd(tens), .seg(seg_tens));

    reg [16:0] refresh_count;         // fast counter, top bit picks the digit
    always @(posedge clk) begin
        if (rst) refresh_count <= 0;
        else     refresh_count <= refresh_count + 1;
    end

    always @(*) begin
        an  = 4'b1111;                // all digits off
        seg = 7'b1111111;             // all segments off

        if (in_walk) begin
            if (refresh_count[16] == 0) begin
                an  = 4'b1110;        // right digit on
                seg = seg_ones;
            end
            else if (tens != 0) begin
                an  = 4'b1101;        // left digit on (blank if tens = 0)
                seg = seg_tens;
            end
        end
    end

    assign dp = 1;                    // decimal point off

endmodule