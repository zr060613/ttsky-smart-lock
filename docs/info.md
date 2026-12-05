## How it works

`tt_um_smart_lock` is a synchronous digital ASIC module implementing a 4-digit programmable smart security password lock controller designed for SkyWater 130nm at 50 MHz.

The design is partitioned into three clean submodules under the Tiny Tapeout top-level wrapper:
1. **`btn_edge_sync`**: Two-stage flip-flop synchronizer for all 8 external inputs (`ui_in[7:0]`) to eliminate metastability, plus rising-edge pulse detectors for `enter_btn` and `lock_btn`.
2. **`lock_fsm`**: A 7-state Moore finite state machine (`ST_IDLE`, `ST_INPUT`, `ST_CHECK`, `ST_UNLOCKED`, `ST_ERR_ALARM`, `ST_LOCKED_OUT`, `ST_CHG_PWD`) with a 16-bit programmable password register (default `1-2-3-4`), 3-strike anti-brute-force lockout with cooldown timer, abort-safe online password update, and a DFT `test_mode` pin for accelerated verification.
3. **`seg7_decoder`**: Pure combinational common-cathode 7-segment display decoder outputting current digit index (`0`-`3`) or status characters (`U` unlocked, `E` error, `L` locked out, `C` change password) on `uio_out[6:0]` plus decimal point indicator on `uio_out[7]`.

## How to test

1. Apply active-low reset (`rst_n = 0` for several clock cycles, then `rst_n = 1`).
2. Optionally set `ui_in[7] = 1` (`test_mode`) for fast simulation timers (4-cycle error alarm, 16-cycle lockout cooldown).
3. Enter the default password `1 -> 2 -> 3 -> 4`: set `ui_in[3:0]` to each digit and toggle `ui_in[4]` (`enter_btn`) high then low. `uo_out[0]` (`unlocked`) asserts high and `uio_out[6:0]` displays `U`.
4. Toggle `ui_in[6]` (`lock_btn`) to re-lock. Enter three consecutive wrong passwords to trigger `uo_out[1]` (`locked_out`) and `uo_out[2]` (`alarm`).
5. While unlocked, set `ui_in[5] = 1` (`chg_mode`) and enter 4 new digits to update the stored password and automatically re-lock.

## External hardware

Optional common-cathode 7-segment display connected to `uio_out[7:0]`, four DIP switches/keypad on `ui_in[3:0]`, pushbuttons on `ui_in[4]` / `ui_in[6]`, and LEDs on `uo_out[7:0]`.
