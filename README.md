**Binary Clock / Pomodoro Top-Level**

Overview
- **Description:** A compact binary clock with an integrated Pomodoro timer implemented in Verilog. The top-level module is `Binary_Clock_Top` (see [projects/application_project/top_module.v](projects/application_project/top_module.v)).

**Top-Level Module**
- **Module:** `Binary_Clock_Top`
- **Purpose:** Instantiates the clock divider, the timekeeper FSM (BCD timekeeping), and the Pomodoro FSM. Provides mode switching and maps internal signals to the physical outputs (with output inversion for active-low devices).

Signals
- **Inputs:** `clk` (system clock), `por` (power-on/reset-related input), `sw1`, `sw2`, `sw4`, `sw5` (user switches/buttons).
- **Outputs:** `s_ones`, `s_tens`, `m_ones`, `m_tens`, `h_ones`, `h_tens` (BCD outputs for seconds/minutes/hours), `pm` (AM/PM indicator), `sf_led` (5-bit Pomodoro LED ring), `buzzer`.
- **Reset:** The design derives an internal active-high reset `rst` as `~por` (i.e. `rst` asserted when `por` is low).
- **Output Inversion:** Physical outputs are assigned as inverted internal signals (e.g. `assign s_ones = ~int_s_ones`) to support active-low displays/components.

Modules and How They Work

- **Clock_Divider**
	- **Interface:** `Clock_Divider(input clk, rst, output en_1hz)`
	- **Function:** A simple up-counter that asserts a one-second enable pulse `en_1hz` when the internal 15-bit counter reaches `15'h7FFF`.

- **Timekeeper_FSM**
	- **Purpose:** Maintains BCD time for seconds, minutes, and hours with manual set buttons.
	- **Registers:** `s_ones` (4-bit), `s_tens` (3-bit), `m_ones` (4-bit), `m_tens` (3-bit), `h_ones` (4-bit), `h_tens` (1-bit), `pm` (1-bit).
	- **Button handling:** Edges detected by sampling `btn_set_hr` and `btn_set_min` into delayed registers; rising-edge detection produces `hr_tick` and `min_tick` for manual increments.
	- **Tick logic:**
		- `tick_sec` = `en_1hz` (every second)
		- `tick_min` = minute carry from seconds (`time_m_tick`) OR manual `min_tick`
		- `tick_hr` = hour carry from minutes (`time_h_tick` && !`min_tick`) OR manual `hr_tick`
	- **Behavior:**
		- Seconds increment on `tick_sec`, rolling to minutes when 59 -> 00.
		- Minutes increment on `tick_min`, rolling to hours when 59 -> 00.
		- Hours use 12-hour BCD logic; the `pm` flag toggles on the 11 -> 12 transition.
	- **Output:** Generates `en_1min_out` (true when seconds roll from 59->00) used by the Pomodoro FSM.

- **Pomo_FSM** (Pomodoro timer)
	- **Purpose:** Implements a compact Pomodoro timer with three states and an LED shift pattern to show progress.
	- **States (localparam):** `IDLE = 2'b00`, `COUNTING = 2'b01`, `ALARM = 2'b10`.
	- **Inputs:** `btn_start`, `btn_reset`, `btn_length` (mapped from `sw4`, `sw5`, `sw2` depending on mode).
	- **Key registers:** `interval_cnt` (4-bit down/compare counter), `alarm_sec` (2-bit second counter for alarm duration), `long_mode`, `is_break`, and a 5-bit `leds` shift register.
	- **Interval target LUT:** A small combinational lookup maps `{is_break,long_mode}` to an `interval_target` value to support multiple preset durations (reduces combinational complexity vs. many comparators).
	- **Behavior by state:**
		- `IDLE`: shows idle LED pattern; `length_tick` toggles `long_mode` (when not in break); `start_tick` moves to `COUNTING` and primes the LEDs.
		- `COUNTING`: advances `interval_cnt` on each `en_1min`; when `interval_cnt==interval_target`, the LED shift occurs; when the last LED shifts out, transition to `ALARM` and set `alarm_sec`.
		- `ALARM`: asserts `buzzer` and special LED pattern; counts down `alarm_sec` using `en_1hz`, then clears `buzzer`, flips `is_break`, and returns to `IDLE`.

State Summary (Pomodoro)
- **IDLE:** Timer stopped; LEDs show base indicator. `start` begins timer, `length` toggles long/short when applicable.
- **COUNTING:** Timer running; `en_1min` increments progress and shifts LEDs periodically according to the chosen interval.
- **ALARM:** Timer finished; `buzzer` asserted briefly and LEDs show alarm pattern; returns to `IDLE` and flips break/work mode.

Mode Selection and Buttons
- **Mode switch:** `sw1` toggles `sys_mode` on a rising edge. `sys_mode == 0` is the clock-set mode (default on reset) and `sys_mode == 1` is Pomodoro mode.
- **When `sys_mode == 0` (Clock mode):**
	- `sw4` -> `set_hr` (increment hours on press edge)
	- `sw5` -> `set_min` (increment minutes on press edge)
- **When `sys_mode == 1` (Pomodoro mode):**
	- `sw4` -> `pomo_start` (start/stop)
	- `sw5` -> `pomo_reset` (reset)
	- `sw2` -> `btn_length` (select short/long interval)

Usage
- **Top-level:** instantiate `Binary_Clock_Top` and connect `clk`, `por`, and switches. See [projects/application_project/top_module.v](projects/application_project/top_module.v) for the reference implementation.
- **Setting time:** Toggle `sw1` to enter clock mode (if not already). Press `sw4` to increment hours and `sw5` to increment minutes (edge sensitive).
- **Pomodoro:** Toggle `sw1` into Pomodoro mode. Use `sw2` to select interval length, `sw4` to start/pause, and `sw5` to reset.

Notes & Suggestions
- The `Clock_Divider` counter threshold (`15'h7FFF`) assumes a particular input clock frequency for a 1 Hz pulse; if your board clock differs, adjust the counter width/terminal condition accordingly.
- Output inversion is present to support active-low displays; remove inversion assignments if using active-high hardware.
- The design favors small LUT/P-term usage (optimized for older Xilinx ISE tools). Changing logic style (e.g., replacing shift LEDs with arithmetic) may increase resource usage.

Files
- Top-level Verilog: [projects/application_project/top_module.v](projects/application_project/top_module.v)

