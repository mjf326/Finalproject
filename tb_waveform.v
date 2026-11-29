`timescale 1ns / 1ps
//////////////////////////////////////////////////////////////////////////////////
// Company: 
// Engineer: 
// 
// Create Date: 11/29/2026 09:18:58 AM
// Design Name: 
// Module Name: tb_waveform
// Project Name: 
// Target Devices: 
// Tool Versions: 
// Description: 
// 
// Dependencies: 
// 
// Revision:
// Revision 0.01 - File Created
// Additional Comments:
// 
//////////////////////////////////////////////////////////////////////////////////


`timescale 1ns / 1ps
//==============================================================================
// Waveform testbench - made to be READ in the Vivado waveform window
//
// Time is sped up: CLK_HZ = 10, so 1 "second" of the controller = 10 clocks
// = 100 ns on the waveform. The signal `sim_seconds` counts real controller
// seconds so you can line up the story below.
//
// Story (sim_seconds, counted from the moment reset is released):
//     0 -  30  NS green          (no button yet)
//    30 -  35  NS yellow
//    35 -  45  EW green
//    45        BUTTON pressed during EW green  -> EW green ends early
//    45 -  50  EW yellow
//    50 -  65  WALK, countdown 15 -> 1          (all vehicle lights red)
//    65 -  75  NS green  (the opposite pair goes green)
//    75        BUTTON pressed during NS green   -> NS green ends early
//    75 -  80  NS yellow
//    80 -  95  WALK, countdown 15 -> 1
//    95 - 125  EW green  (full 30 s)
//   125 - 130  EW yellow
//   127        BUTTON pressed during EW YELLOW  -> yellow finishes first
//   130 - 145  WALK, countdown 15 -> 1
//   145 - 175  NS green  (full 30 s, no button)
//   175 - 180  NS yellow
//   180 - 190  EW green  (end of simulation)
//
// In Vivado set the radix of `state_name` to ASCII, `countdown` and
// `sim_seconds` to Unsigned Decimal.
//==============================================================================
module tb_waveform;

    localparam CLK_HZ = 10;
    localparam SEC    = CLK_HZ;           // clock cycles in one "second"

    //---- signals shown in the waveform (listed in a sensible order) ----------
    reg        clk = 0;
    reg        rst = 1;
    reg        P_R = 0;                   // the walk button

    wire [2:0] ns_light;                  // {red, yellow, green}
    wire [2:0] ew_light;                  // {red, yellow, green}
    wire       Ps;                        // walk light
    wire [6:0] seg;
    wire [3:0] an;
    wire       dp;

    reg [71:0] state_name;                // state shown as text
    wire [5:0] countdown = dut.remaining; // walk countdown number
    reg [15:0] tb_clocks = 0;             // clock cycles since reset released
    wire [8:0] sim_seconds = tb_clocks / SEC;   // controller seconds since reset released

    //---- the design under test ----------------------------------------------
    traffic_signal_controller #(.CLK_HZ(CLK_HZ), .TG(30), .TY(5), .TP(15)) dut (
        .clk(clk), .rst(rst), .P_R(P_R),
        .ns_light(ns_light), .ew_light(ew_light), .Ps(Ps),
        .seg(seg), .dp(dp), .an(an));

    //---- clock: 10 ns period -------------------------------------------------
    always #5 clk = ~clk;

    //---- turn the state number into readable text ---------------------------
    always @(*) begin
        case (dut.state)
            3'd0:    state_name = "NS_GREEN ";
            3'd1:    state_name = "NS_YELLOW";
            3'd2:    state_name = "WALK_1   ";
            3'd3:    state_name = "EW_GREEN ";
            3'd4:    state_name = "EW_YELLOW";
            3'd5:    state_name = "WALK_2   ";
            default: state_name = "?????????";
        endcase
    end

    //---- count controller seconds (starts when reset is released) -----------
    always @(posedge clk) begin
        if (rst) tb_clocks <= 0;
        else     tb_clocks <= tb_clocks + 1;
    end

    //---- helpers -------------------------------------------------------------
    task wait_seconds(input integer n);
        begin repeat (n * SEC) @(posedge clk); end
    endtask

    task press_button;                    // hold the button for 1 second
        begin
            $display("t=%0d s : BUTTON PRESSED  (state = %0s)", sim_seconds, state_name);
            P_R = 1;
            wait_seconds(1);
            P_R = 0;
        end
    endtask

    // print a line every time the state changes
    always @(dut.state) begin
        #1;                               // let state_name update first
        $display("t=%0d s : state -> %0s   NS=%b EW=%b walk=%b",
                 sim_seconds, state_name, ns_light, ew_light, Ps);
    end

    //---- the story -----------------------------------------------------------
    initial begin
        $dumpfile("waveform.vcd");
        $dumpvars(0, tb_waveform);

        repeat (5) @(posedge clk);        // hold reset for a few clocks
        rst = 0;                          // release reset: NS green starts

        wait_seconds(45);                 // NS green, NS yellow, EW green ...
        press_button;                     // press during EW green (t = 45)

        wait_seconds(29);                 // t = 75, NS green is running
        press_button;                     // press during NS green

        wait_seconds(51);                 // t = 127, EW yellow is running
        press_button;                     // press during EW yellow

        wait_seconds(62);                 // t = 190
        $display("Done at t=%0d s", sim_seconds);
        $finish;
    end

endmodule