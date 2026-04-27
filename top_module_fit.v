`timescale 1ns / 1ps

/**
For this design to fit, do the following:

in the Design > Proces pane, right click Fit and select Process Properties
Change the collapsing P-term limit (advanced) to 10.
Change the logic optimization to density.
**/

module Binary_Clock_Top (
    input clk, por,
	 input sw1, sw3, sw5, sw6,
    output [3:0] s_ones, 
    output [2:0] s_tens,
    output [3:0] m_ones, 
    output [2:0] m_tens,
    output [3:0] h_ones, 
    output [0:0] h_tens,
    output pm,
    output [4:0] sf_led,
    output buzzer
);
    wire rst = ~por;

    // Internal wires
    wire [3:0] int_s_ones, int_m_ones, int_h_ones;
    wire [2:0] int_s_tens, int_m_tens;
    wire int_h_tens, int_pm, int_buzzer;
    wire [4:0] int_sf_led;
    wire en_1hz, en_1min;

    // Mode Multiplexing
    reg sys_mode, sw1_d;
    always @(posedge clk) begin
        if (rst) begin
            sys_mode <= 0;
            sw1_d <= 0;
        end else begin
            sw1_d <= sw1;
            if (sw1 && !sw1_d) sys_mode <= ~sys_mode;
        end
    end

    // AND gates instead of ternary multiplexers saves P-Terms
    wire set_hr     = ~sys_mode & sw5;
    wire set_min    = ~sys_mode & sw6;
    wire pomo_start = sys_mode & sw5;
    wire pomo_reset = sys_mode & sw6;

    // Output Inversion for Active-Low components
    assign s_ones = ~int_s_ones;
    assign s_tens = ~int_s_tens;
    assign m_ones = ~int_m_ones; 
    assign m_tens = ~int_m_tens;
    assign h_ones = ~int_h_ones; 
    assign h_tens = ~int_h_tens;
    assign pm     = ~int_pm;
    assign sf_led = ~int_sf_led;
    assign buzzer = ~int_buzzer;

    Clock_Divider div_inst (
        .clk(clk), .rst(rst), .en_1hz(en_1hz)
    );

    Timekeeper_FSM clock_inst (
        .clk(clk), .rst(rst), .en_1hz(en_1hz),
        .btn_set_hr(set_hr), .btn_set_min(set_min),
        .s_ones(int_s_ones), .s_tens(int_s_tens),
        .m_ones(int_m_ones), .m_tens(int_m_tens),
        .h_ones(int_h_ones), .h_tens(int_h_tens),
        .pm(int_pm), .en_1min_out(en_1min)
    );

    Pomo_FSM pomo_inst (
        .clk(clk), .rst(rst), .en_1min(en_1min), .en_1hz(en_1hz),
        .btn_start(pomo_start), .btn_reset(pomo_reset), .btn_length(sw3),
        .leds(int_sf_led), .buzzer(int_buzzer)
    );
endmodule

// -------------------------------------------------------------------------
// CLOCK DIVIDER
// -------------------------------------------------------------------------
module Clock_Divider(input clk, rst, output en_1hz);
    reg [14:0] count;
    always @(posedge clk) count <= rst ? 15'd0 : count + 1'b1;
    assign en_1hz = (count == 15'h7FFF);
endmodule

// -------------------------------------------------------------------------
// TIMEKEEPER (BCD Logic)
// -------------------------------------------------------------------------
module Timekeeper_FSM(
    input clk, rst, en_1hz, btn_set_hr, btn_set_min,
    output reg [3:0] s_ones, output reg [2:0] s_tens,
    output reg [3:0] m_ones, output reg [2:0] m_tens,
    output reg [3:0] h_ones, output reg [0:0] h_tens,
    output reg pm, output en_1min_out
);
    reg btn_hr_d, btn_min_d;
    always @(posedge clk) begin
        btn_hr_d <= btn_set_hr;
        btn_min_d <= btn_set_min;
    end
    
    wire hr_tick = (btn_set_hr && !btn_hr_d);
    wire min_tick = (btn_set_min && !btn_min_d);

    // Separating the carry logic from the enable logic saves deeply nested P-terms
    wire time_m_tick = en_1hz && (s_ones == 9) && (s_tens == 5);
    wire time_h_tick = time_m_tick && (m_ones == 9) && (m_tens == 5);
    
    wire tick_sec = en_1hz;
    wire tick_min = time_m_tick || min_tick;
    wire tick_hr  = (time_h_tick && !min_tick) || hr_tick;

    assign en_1min_out = time_m_tick;

    always @(posedge clk) begin
        if (rst) begin
            {s_ones, s_tens, m_ones, m_tens} <= 0;
            h_ones <= 2; h_tens <= 1; pm <= 0;
        end else begin
            // Seconds
            if (tick_sec) begin
                if (s_ones == 9) begin
                    s_ones <= 0;
                    s_tens <= (s_tens == 5) ? 0 : s_tens + 1;
                end else begin
                    s_ones <= s_ones + 1;
                end
            end

            // Minutes
            if (tick_min) begin
                if (m_ones == 9) begin
                    m_ones <= 0;
                    m_tens <= (m_tens == 5) ? 0 : m_tens + 1;
                end else begin
                    m_ones <= m_ones + 1;
                end
            end

            // Hours
            if (tick_hr) begin
                if (h_tens == 1 && h_ones == 2) begin
                    h_ones <= 1; h_tens <= 0;
                end else if (h_ones == 9) begin
                    h_ones <= 0; h_tens <= 1;
                end else begin
                    h_ones <= h_ones + 1;
                end
                
                // AM/PM Toggle triggers on the 11:59:59 -> 12:00:00 transition
                if (h_tens == 1 && h_ones == 1) pm <= ~pm;
            end
        end
    end
endmodule

// -------------------------------------------------------------------------
// POMODORO FSM (Optimized with Shift Register)
// -------------------------------------------------------------------------
module Pomo_FSM(
    input clk, rst, en_1min, en_1hz,
    input btn_start, btn_reset, btn_length,
    output reg [4:0] leds, output reg buzzer
);
    localparam IDLE = 2'b00, COUNTING = 2'b01, ALARM = 2'b10;
    reg [1:0] state;
    
    reg [3:0] interval_cnt; // Replaces the 6-bit down counter
    reg [1:0] alarm_sec;
    reg start_d, reset_d, length_d, long_mode, is_break;
    
    always @(posedge clk) begin
        start_d <= btn_start;
        reset_d <= btn_reset;
        length_d <= btn_length;
    end
    
    wire start_tick = btn_start && !start_d;
    wire reset_tick = btn_reset && !reset_d;
    wire length_tick = btn_length && !length_d;

    // Interval Target LUT (Massive P-term reduction vs. raw comparators)
    reg [3:0] interval_target;
    always @(*) begin
        case ({is_break, long_mode})
            2'b00: interval_target = 4; // 25 min timer -> shift LED every 5 mins
            2'b01: interval_target = 9; // 50 min timer -> shift LED every 10 mins
            2'b10: interval_target = 0; // 5 min break -> shift LED every 1 min
            2'b11: interval_target = 1; // 10 min break -> shift LED every 2 mins
        endcase
    end

    always @(posedge clk) begin
        if (rst || reset_tick) begin
            state <= IDLE;
            is_break <= 0;
            interval_cnt <= 0;
            leds <= 0; 
            buzzer <= 0;
        end else begin
            case (state)
                IDLE: begin
                    buzzer <= 0;
                    interval_cnt <= 0;
                    leds <= is_break ? 5'b00100 : 5'b00000; 
                    
                    if (length_tick && !is_break) long_mode <= ~long_mode;
                    
                    if (start_tick) begin
                        state <= COUNTING;
                        leds <= 5'b11111;
                    end
                end
                
                COUNTING: begin
                    if (start_tick) begin
                        state <= IDLE; 
                        is_break <= 0;
                    end else if (en_1min) begin
                        if (interval_cnt == interval_target) begin
                            interval_cnt <= 0;
                            leds <= {1'b0, leds[4:1]}; // Shift register instead of math
                            
                            // When the last LED shifts out, trigger alarm
                            if (leds == 5'b00001) begin
                                state <= ALARM; 
                                alarm_sec <= 3;
                            end
                        end else begin
                            interval_cnt <= interval_cnt + 1;
                        end
                    end
                end
                
                ALARM: begin
                    buzzer <= 1; 
                    leds <= 5'b10101;
                    if (en_1hz) begin
                        if (alarm_sec == 1) begin
                            buzzer <= 0; 
                            state <= IDLE; 
                            is_break <= ~is_break;
                        end else begin
                            alarm_sec <= alarm_sec - 1;
                        end
                    end
                end
                default: state <= IDLE;
            endcase
        end
    end
endmodule