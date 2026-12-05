`default_nettype none

// =============================================================================
// Module: btn_edge_sync
// Description:
//   Two-stage flip-flop synchronizer for all 8 external inputs (ui_in[7:0])
//   to prevent metastability, plus rising-edge pulse generators for the
//   enter_btn (ui_in[4]) and lock_btn (ui_in[6]) pushbuttons.
// =============================================================================
module btn_edge_sync (
    input  wire       clk,
    input  wire       rst_n,
    input  wire [7:0] ui_in,
    output wire [3:0] digit_sync,
    output wire       enter_pulse,
    output wire       chg_mode_sync,
    output wire       lock_pulse,
    output wire       test_mode_sync
);

    reg [7:0] sync_ff1;
    reg [7:0] sync_ff2;
    reg       enter_prev;
    reg       lock_prev;

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            sync_ff1   <= 8'd0;
            sync_ff2   <= 8'd0;
            enter_prev <= 1'b0;
            lock_prev  <= 1'b0;
        end else begin
            sync_ff1   <= ui_in;
            sync_ff2   <= sync_ff1;
            enter_prev <= sync_ff2[4];
            lock_prev  <= sync_ff2[6];
        end
    end

    assign digit_sync     = sync_ff2[3:0];
    assign enter_pulse    = sync_ff2[4] & (~enter_prev);
    assign chg_mode_sync  = sync_ff2[5];
    assign lock_pulse     = sync_ff2[6] & (~lock_prev);
    assign test_mode_sync = sync_ff2[7];

endmodule

`default_nettype wire
