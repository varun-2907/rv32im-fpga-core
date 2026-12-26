`timescale 1ns/1ps
// Complete integer division in 32 clock cycles, using a restoring shift-and-subtract loop.
module rv32m_divider (
    input  wire        clk,           // Divider clock.
    input  wire        rst,           // Clears the divider state.
    input  wire        cancel,        // Aborts an active operation.
    input  wire        start,         // Starts a division request.
    input  wire        acknowledge,   // Consumes a completed result.
    input  wire        signed_mode,   // Enables signed DIV or REM behavior.
    input  wire        remainder_mode,// Return remainder instead of quotient.
    input  wire [31:0] dividend,      // Left-hand division operand.
    input  wire [31:0] divisor,       // Right-hand division operand.
    output reg         busy,          // Operation is active.
    output reg         done,          // Operation produced a result.
    output reg  [31:0] result        // Quotient or remainder.
);

    reg [31:0] quotient; // Shifted quotient accumulator.
    reg [31:0] divisor_abs; // Absolute divisor for unsigned internal work.
    reg [32:0] remainder; // Partial remainder accumulator.
    reg [5:0] iteration; // Counts the 32 iterative division steps.
    reg quotient_negative; // Records whether quotient needs a sign correction.
    reg remainder_negative; // Records whether remainder needs a sign correction.
    reg remainder_select; // Latches whether to return remainder or quotient.

    // Bring down one quotient bit, then decide whether the divisor fits.
    wire [32:0] shifted_remainder = {remainder[31:0], quotient[31]};
    wire [32:0] difference = shifted_remainder - {1'b0, divisor_abs};
    wire subtract = shifted_remainder >= {1'b0, divisor_abs};
    wire [32:0] next_remainder = subtract ? difference : shifted_remainder;
    wire [31:0] next_quotient = {quotient[30:0], subtract};
    wire [31:0] corrected_quotient =
        quotient_negative ? (~next_quotient + 32'd1) : next_quotient;
    wire [31:0] corrected_remainder =
        remainder_negative ? (~next_remainder[31:0] + 32'd1) : next_remainder[31:0];

    always @(posedge clk or posedge rst) begin
        if (rst) begin
            busy <= 1'b0;
            done <= 1'b0;
            result <= 32'd0;
            quotient <= 32'd0;
            divisor_abs <= 32'd0;
            remainder <= 33'd0;
            iteration <= 6'd0;
            quotient_negative <= 1'b0;
            remainder_negative <= 1'b0;
            remainder_select <= 1'b0;
        end else if (cancel) begin
            busy <= 1'b0;
            done <= 1'b0;
        end else begin
            if (done && acknowledge)
                done <= 1'b0;
            if (start && !busy && !done) begin
                if (divisor == 32'd0) begin
                    result <= remainder_mode ? dividend : 32'hFFFF_FFFF;
                    done <= 1'b1;
                end else if (signed_mode && dividend == 32'h8000_0000 &&
                             divisor == 32'hFFFF_FFFF) begin
                    result <= remainder_mode ? 32'd0 : 32'h8000_0000;
                    done <= 1'b1;
                end else begin
                    quotient <= (signed_mode && dividend[31]) ?
                                (~dividend + 32'd1) : dividend;
                    divisor_abs <= (signed_mode && divisor[31]) ?
                                   (~divisor + 32'd1) : divisor;
                    remainder <= 33'd0;
                    iteration <= 6'd0;
                    quotient_negative <= signed_mode && (dividend[31] ^ divisor[31]);
                    remainder_negative <= signed_mode && dividend[31];
                    remainder_select <= remainder_mode;
                    busy <= 1'b1;
                end
            end else if (busy) begin
                quotient <= next_quotient;
                remainder <= next_remainder;
                if (iteration == 6'd31) begin
                    result <= remainder_select ? corrected_remainder : corrected_quotient;
                    busy <= 1'b0;
                    done <= 1'b1;
                end else begin
                    iteration <= iteration + 1'b1;
                end
            end
        end
    end
endmodule
