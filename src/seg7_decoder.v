`default_nettype none

// =============================================================================
// Module: seg7_decoder
// Description:
//   Pure combinational 7-segment display decoder (active-high common-cathode).
//   Bit order: seg7[6:0] = {g, f, e, d, c, b, a}
//     - ST_IDLE / ST_INPUT : displays current digit_idx ('0', '1', '2', '3')
//     - ST_UNLOCKED        : displays 'U'
//     - ST_ERR_ALARM       : displays 'E'
//     - ST_LOCKED_OUT      : displays 'L'
//     - ST_CHG_PWD         : displays 'C'
//     - ST_CHECK / default : displays '-'
// =============================================================================
module seg7_decoder (
    input  wire [2:0] state,
    input  wire [1:0] digit_idx,
    output reg  [6:0] seg7,
    output wire       seg7_dp
);

    localparam [2:0] ST_IDLE       = 3'd0;
    localparam [2:0] ST_INPUT      = 3'd1;
    localparam [2:0] ST_CHECK      = 3'd2;
    localparam [2:0] ST_UNLOCKED   = 3'd3;
    localparam [2:0] ST_ERR_ALARM  = 3'd4;
    localparam [2:0] ST_LOCKED_OUT = 3'd5;
    localparam [2:0] ST_CHG_PWD    = 3'd6;

    // Active-high segment patterns: {g, f, e, d, c, b, a}
    localparam [6:0] SEG_0    = 7'b011_1111;
    localparam [6:0] SEG_1    = 7'b000_0110;
    localparam [6:0] SEG_2    = 7'b101_1011;
    localparam [6:0] SEG_3    = 7'b100_1111;
    localparam [6:0] SEG_U    = 7'b011_1110;
    localparam [6:0] SEG_E    = 7'b111_1001;
    localparam [6:0] SEG_L    = 7'b011_1000;
    localparam [6:0] SEG_C    = 7'b011_1001;
    localparam [6:0] SEG_DASH = 7'b100_0000;

    always @(*) begin
        seg7 = SEG_DASH;
        case (state)
            ST_IDLE,
            ST_INPUT: begin
                case (digit_idx)
                    2'd0: seg7 = SEG_0;
                    2'd1: seg7 = SEG_1;
                    2'd2: seg7 = SEG_2;
                    2'd3: seg7 = SEG_3;
                endcase
            end
            ST_UNLOCKED:   seg7 = SEG_U;
            ST_ERR_ALARM:  seg7 = SEG_E;
            ST_LOCKED_OUT: seg7 = SEG_L;
            ST_CHG_PWD:    seg7 = SEG_C;
            ST_CHECK:      seg7 = SEG_DASH;
            default:       seg7 = SEG_DASH;
        endcase
    end

    assign seg7_dp = (state == ST_ERR_ALARM)  ||
                     (state == ST_LOCKED_OUT) ||
                     (state == ST_CHG_PWD);

endmodule

`default_nettype wire
