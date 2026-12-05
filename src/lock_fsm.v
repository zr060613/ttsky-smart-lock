`default_nettype none

// =============================================================================
// Module: lock_fsm
// Description:
//   Core 7-state finite state machine for the Smart Security Digital Password
//   Lock ASIC. Features:
//     - 4-digit (16-bit) programmable password (default: 1 -> 2 -> 3 -> 4)
//     - 3-strike anti-brute-force lockout with cooldown timer
//     - Safe in-place password change while unlocked (abort-safe)
//     - DFT test_mode for fast simulation and ATE verification
//     - Glitch-free Moore state outputs
// =============================================================================
module lock_fsm (
    input  wire       clk,
    input  wire       rst_n,
    input  wire [3:0] digit_sync,
    input  wire       enter_pulse,
    input  wire       chg_mode_sync,
    input  wire       lock_pulse,
    input  wire       test_mode_sync,
    output wire [2:0] state_out,
    output wire [1:0] digit_idx_out,
    output wire [1:0] err_cnt_out,
    output wire       unlocked,
    output wire       locked_out,
    output wire       alarm,
    output wire       chg_active
);

    // -------------------------------------------------------------------------
    // State Encoding
    // -------------------------------------------------------------------------
    localparam [2:0] ST_IDLE       = 3'd0;
    localparam [2:0] ST_INPUT      = 3'd1;
    localparam [2:0] ST_CHECK      = 3'd2;
    localparam [2:0] ST_UNLOCKED   = 3'd3;
    localparam [2:0] ST_ERR_ALARM  = 3'd4;
    localparam [2:0] ST_LOCKED_OUT = 3'd5;
    localparam [2:0] ST_CHG_PWD    = 3'd6;

    // Default password: 1 -> 2 -> 3 -> 4 (digit0=1, digit1=2, digit2=3, digit3=4)
    localparam [15:0] DEFAULT_PWD = 16'h4321;

    // Timer thresholds (count from 0 to LIMIT inclusive)
    // Normal mode @ 50 MHz: alarm = 0.10 s (5,000,000 cycles), lockout ~ 0.34 s
    // Fast DFT test mode:   alarm = 4 cycles,                  lockout = 16 cycles
    localparam [23:0] ALARM_LIMIT_NORM   = 24'd4_999_999;
    localparam [23:0] ALARM_LIMIT_FAST   = 24'd3;
    localparam [23:0] LOCKOUT_LIMIT_NORM = 24'd16_777_214;
    localparam [23:0] LOCKOUT_LIMIT_FAST = 24'd15;

    // -------------------------------------------------------------------------
    // Internal Registers
    // -------------------------------------------------------------------------
    reg [2:0]  state;
    reg [1:0]  digit_idx;
    reg [1:0]  err_cnt;
    reg [15:0] stored_pwd;
    reg [15:0] input_buf;
    reg [23:0] timer_cnt;

    wire [23:0] alarm_limit   = test_mode_sync ? ALARM_LIMIT_FAST   : ALARM_LIMIT_NORM;
    wire [23:0] lockout_limit = test_mode_sync ? LOCKOUT_LIMIT_FAST : LOCKOUT_LIMIT_NORM;

    // -------------------------------------------------------------------------
    // Sequential State Machine & Datapath
    // -------------------------------------------------------------------------
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            state      <= ST_IDLE;
            digit_idx  <= 2'd0;
            err_cnt    <= 2'd0;
            stored_pwd <= DEFAULT_PWD;
            input_buf  <= 16'd0;
            timer_cnt  <= 24'd0;
        end else begin
            case (state)
                // -------------------------------------------------------------
                // ST_IDLE: Waiting for the first password digit
                // -------------------------------------------------------------
                ST_IDLE: begin
                    timer_cnt <= 24'd0;
                    if (enter_pulse) begin
                        input_buf[3:0] <= digit_sync;
                        digit_idx      <= 2'd1;
                        state          <= ST_INPUT;
                    end
                end

                // -------------------------------------------------------------
                // ST_INPUT: Capturing digits 1, 2, and 3
                // -------------------------------------------------------------
                ST_INPUT: begin
                    if (lock_pulse) begin
                        digit_idx <= 2'd0;
                        input_buf <= 16'd0;
                        state     <= ST_IDLE;
                    end else if (enter_pulse) begin
                        case (digit_idx)
                            2'd1: begin
                                input_buf[7:4] <= digit_sync;
                                digit_idx      <= 2'd2;
                            end
                            2'd2: begin
                                input_buf[11:8] <= digit_sync;
                                digit_idx       <= 2'd3;
                            end
                            2'd3: begin
                                input_buf[15:12] <= digit_sync;
                                digit_idx        <= 2'd0;
                                state            <= ST_CHECK;
                            end
                            default: begin
                                digit_idx <= 2'd0;
                                input_buf <= 16'd0;
                                state     <= ST_IDLE;
                            end
                        endcase
                    end
                end

                // -------------------------------------------------------------
                // ST_CHECK: Single-cycle 16-bit parallel password comparison
                // -------------------------------------------------------------
                ST_CHECK: begin
                    timer_cnt <= 24'd0;
                    if (input_buf == stored_pwd) begin
                        err_cnt   <= 2'd0;
                        input_buf <= 16'd0;
                        state     <= ST_UNLOCKED;
                    end else begin
                        input_buf <= 16'd0;
                        if (err_cnt == 2'd2) begin
                            err_cnt <= 2'd3;
                            state   <= ST_LOCKED_OUT;
                        end else begin
                            err_cnt <= err_cnt + 2'd1;
                            state   <= ST_ERR_ALARM;
                        end
                    end
                end

                // -------------------------------------------------------------
                // ST_UNLOCKED: Door/device unlocked; allow re-lock or pwd change
                // -------------------------------------------------------------
                ST_UNLOCKED: begin
                    digit_idx <= 2'd0;
                    timer_cnt <= 24'd0;
                    if (lock_pulse) begin
                        state <= ST_IDLE;
                    end else if (chg_mode_sync) begin
                        input_buf <= 16'd0;
                        state     <= ST_CHG_PWD;
                    end
                end

                // -------------------------------------------------------------
                // ST_ERR_ALARM: Brief error alarm (1st or 2nd wrong attempt)
                // -------------------------------------------------------------
                ST_ERR_ALARM: begin
                    if (lock_pulse || (timer_cnt >= alarm_limit)) begin
                        timer_cnt <= 24'd0;
                        state     <= ST_IDLE;
                    end else begin
                        timer_cnt <= timer_cnt + 24'd1;
                    end
                end

                // -------------------------------------------------------------
                // ST_LOCKED_OUT: 3rd wrong attempt; ignore all keys until cooldown
                // -------------------------------------------------------------
                ST_LOCKED_OUT: begin
                    if (timer_cnt >= lockout_limit) begin
                        timer_cnt <= 24'd0;
                        err_cnt   <= 2'd0;
                        digit_idx <= 2'd0;
                        state     <= ST_IDLE;
                    end else begin
                        timer_cnt <= timer_cnt + 24'd1;
                    end
                end

                // -------------------------------------------------------------
                // ST_CHG_PWD: Online password update (abort-safe)
                // -------------------------------------------------------------
                ST_CHG_PWD: begin
                    if (lock_pulse) begin
                        digit_idx <= 2'd0;
                        input_buf <= 16'd0;
                        state     <= ST_IDLE;
                    end else if (!chg_mode_sync) begin
                        digit_idx <= 2'd0;
                        input_buf <= 16'd0;
                        state     <= ST_UNLOCKED;
                    end else if (enter_pulse) begin
                        case (digit_idx)
                            2'd0: begin
                                input_buf[3:0] <= digit_sync;
                                digit_idx      <= 2'd1;
                            end
                            2'd1: begin
                                input_buf[7:4] <= digit_sync;
                                digit_idx      <= 2'd2;
                            end
                            2'd2: begin
                                input_buf[11:8] <= digit_sync;
                                digit_idx       <= 2'd3;
                            end
                            2'd3: begin
                                stored_pwd <= {digit_sync, input_buf[11:0]};
                                digit_idx  <= 2'd0;
                                input_buf  <= 16'd0;
                                state      <= ST_IDLE;
                            end
                        endcase
                    end
                end

                // -------------------------------------------------------------
                // Fault-tolerant recovery for unused state encoding (3'd7)
                // -------------------------------------------------------------
                default: begin
                    state     <= ST_IDLE;
                    digit_idx <= 2'd0;
                    timer_cnt <= 24'd0;
                    input_buf <= 16'd0;
                end
            endcase
        end
    end

    // -------------------------------------------------------------------------
    // Moore Outputs
    // -------------------------------------------------------------------------
    assign state_out     = state;
    assign digit_idx_out = digit_idx;
    assign err_cnt_out   = err_cnt;
    assign unlocked      = (state == ST_UNLOCKED) || (state == ST_CHG_PWD);
    assign locked_out    = (state == ST_LOCKED_OUT);
    assign alarm         = (state == ST_ERR_ALARM) || (state == ST_LOCKED_OUT);
    assign chg_active    = (state == ST_CHG_PWD);

endmodule

`default_nettype wire
