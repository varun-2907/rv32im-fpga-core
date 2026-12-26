`timescale 1ns/1ps
module button_debounce #(
    parameter integer DEBOUNCE_CYCLES = 1000000
)(
    input  wire clk,
    input  wire rst,
    input  wire button_in,
    output reg  button_pressed
);
    reg button_meta;
    reg button_sync;
    reg button_state;
    reg button_prev;
    reg [31:0] debounce_count;
    localparam integer FILTER_CYCLES =
        (DEBOUNCE_CYCLES < 1) ? 1 : DEBOUNCE_CYCLES;

    always @(posedge clk or posedge rst) begin
        if (rst) begin
            button_meta <= 1'b0;
            button_sync <= 1'b0;
            button_state <= 1'b0;
            button_prev <= 1'b0;
            debounce_count <= 32'd0;
            button_pressed <= 1'b0;
        end else begin
            button_meta <= button_in;
            button_sync <= button_meta;
            button_prev <= button_state;
            button_pressed <= button_state && !button_prev;

            if (button_sync == button_state) begin
                debounce_count <= 32'd0;
            end else if (debounce_count >= FILTER_CYCLES - 1) begin
                button_state <= button_sync;
                debounce_count <= 32'd0;
            end else begin
                debounce_count <= debounce_count + 1'b1;
            end
        end
    end
endmodule

module rv32im_clock_control #(
    parameter integer BOARD_CLK_HZ = 100000000,
    parameter integer SLOW_CORE_HZ = 2,
    parameter integer DEBOUNCE_CYCLES = BOARD_CLK_HZ / 100
)(
    input  wire clk,
    input  wire rst,
    input  wire single_step_mode,
    input  wire step_button,
    output reg  core_clk
);
    localparam integer HALF_PERIOD =
        BOARD_CLK_HZ / (2 * SLOW_CORE_HZ);

    reg mode_meta;
    reg mode_sync;
    reg active_step_mode;
    reg [31:0] divider_count;
    reg step_pending;
    wire step_pressed;

    button_debounce #(
        .DEBOUNCE_CYCLES(DEBOUNCE_CYCLES)
    ) debounce_button (
        .clk(clk),
        .rst(rst),
        .button_in(step_button),
        .button_pressed(step_pressed)
    );

    always @(posedge clk or posedge rst) begin
        if (rst) begin
            mode_meta <= 1'b0;
            mode_sync <= 1'b0;
            active_step_mode <= 1'b0;
            divider_count <= 32'd0;
            step_pending <= 1'b0;
            core_clk <= 1'b0;
        end else begin
            mode_meta <= single_step_mode;
            mode_sync <= mode_meta;

            if (core_clk) begin
                if (active_step_mode) begin
                    core_clk <= 1'b0;
                    if (step_pressed)
                        step_pending <= 1'b1;
                end else if (divider_count >= HALF_PERIOD - 1) begin
                    divider_count <= 32'd0;
                    core_clk <= 1'b0;
                end else begin
                    divider_count <= divider_count + 1'b1;
                end
            end else if (active_step_mode != mode_sync) begin
                active_step_mode <= mode_sync;
                divider_count <= 32'd0;
            end else if (active_step_mode) begin
                if (step_pending || step_pressed) begin
                    core_clk <= 1'b1;
                    step_pending <= 1'b0;
                end
            end else if (divider_count >= HALF_PERIOD - 1) begin
                divider_count <= 32'd0;
                core_clk <= 1'b1;
            end else begin
                divider_count <= divider_count + 1'b1;
            end
        end
    end
endmodule
