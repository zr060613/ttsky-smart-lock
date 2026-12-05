`default_nettype none

// =============================================================================
// Module: tt_um_smart_lock
// Description:
//   Top-level Tiny Tapeout compliant ASIC module for the Smart Security
//   Digital Password Lock controller.
//   Target Process: SkyWater 130nm (1x1 Tile) @ 50 MHz
// =============================================================================
module tt_um_smart_lock (
    input  wire [7:0] ui_in,    // Dedicated inputs
    output wire [7:0] uo_out,   // Dedicated outputs
    input  wire [7:0] uio_in,   // IOs: Input path (unused)
    output wire [7:0] uio_out,  // IOs: Output path (7-segment display + dp)
    output wire [7:0] uio_oe,   // IOs: Enable path (1 = output)
    input  wire       ena,      // Always 1 when the design is powered
    input  wire       clk,      // System clock (50 MHz)
    input  wire       rst_n     // Active-low reset
);

    // -------------------------------------------------------------------------
    // Internal Interconnect Wires
    // -------------------------------------------------------------------------
    wire [3:0] digit_sync;
    wire       enter_pulse;
    wire       chg_mode_sync;
    wire       lock_pulse;
    wire       test_mode_sync;

    wire [2:0] fsm_state;
    wire [1:0] digit_idx;
    wire [1:0] err_cnt;
    wire       unlocked;
    wire       locked_out;
    wire       alarm;
    wire       chg_active;

    wire [6:0] seg7;
    wire       seg7_dp;

    // -------------------------------------------------------------------------
    // 1. Input Two-Stage Synchronizer & Rising-Edge Detector
    // -------------------------------------------------------------------------
    btn_edge_sync u_btn_edge_sync (
        .clk            (clk),
        .rst_n          (rst_n),
        .ui_in          (ui_in),
        .digit_sync     (digit_sync),
        .enter_pulse    (enter_pulse),
        .chg_mode_sync  (chg_mode_sync),
        .lock_pulse     (lock_pulse),
        .test_mode_sync (test_mode_sync)
    );

    // -------------------------------------------------------------------------
    // 2. Core Smart Lock Finite State Machine & Datapath
    // -------------------------------------------------------------------------
    lock_fsm u_lock_fsm (
        .clk            (clk),
        .rst_n          (rst_n),
        .digit_sync     (digit_sync),
        .enter_pulse    (enter_pulse),
        .chg_mode_sync  (chg_mode_sync),
        .lock_pulse     (lock_pulse),
        .test_mode_sync (test_mode_sync),
        .state_out      (fsm_state),
        .digit_idx_out  (digit_idx),
        .err_cnt_out    (err_cnt),
        .unlocked       (unlocked),
        .locked_out     (locked_out),
        .alarm          (alarm),
        .chg_active     (chg_active)
    );

    // -------------------------------------------------------------------------
    // 3. Seven-Segment Display Status Decoder
    // -------------------------------------------------------------------------
    seg7_decoder u_seg7_decoder (
        .state     (fsm_state),
        .digit_idx (digit_idx),
        .seg7      (seg7),
        .seg7_dp   (seg7_dp)
    );

    // -------------------------------------------------------------------------
    // Output Port Mapping
    // -------------------------------------------------------------------------
    assign uo_out  = {digit_idx, err_cnt, chg_active, alarm, locked_out, unlocked};
    assign uio_out = {seg7_dp, seg7};
    assign uio_oe  = 8'hFF;

    // Tie off unused inputs cleanly to prevent linter/synthesis warnings
    wire _unused = &{ena, uio_in, 1'b0};

endmodule

`default_nettype wire
