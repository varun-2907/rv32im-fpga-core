`timescale 1ns/1ps
// Adapt the active-low board reset and connect the processor to FPGA switches and LEDs.
module rv32im_fpga_top #(
    parameter PROGRAM_FILE = "mem/fpga_demo.mem", // FPGA instruction image.
    parameter IMEM_DEPTH = 256,               // Instruction-memory capacity.
    parameter DMEM_DEPTH = 256,               // Data-memory capacity.
    parameter integer BOARD_CLK_HZ = 100000000,
    parameter integer SLOW_CORE_HZ = 2,
    parameter integer DEBOUNCE_CYCLES = BOARD_CLK_HZ / 100
)(
    input  wire       clk,         // Board clock.
    input  wire       reset_n,     // Active-low board reset.
    input  wire [7:0] switches,    // Physical switch input.
    input  wire       step_button, // Physical button for single-step mode.
    output wire [7:0] leds,        // Physical LED output.
    output wire       core_halted  // Indicates processor stopped.
);

    reg [1:0] reset_sync; // Two-stage synchronizer for the active-low external reset.
    always @(posedge clk or negedge reset_n) begin
        if (!reset_n)
            reset_sync <= 2'b00;
        else
            reset_sync <= {reset_sync[0], 1'b1};
    end
    wire rst = ~reset_sync[1];
    wire core_clk;

    rv32im_clock_control #(
        .BOARD_CLK_HZ(BOARD_CLK_HZ),
        .SLOW_CORE_HZ(SLOW_CORE_HZ),
        .DEBOUNCE_CYCLES(DEBOUNCE_CYCLES)
    ) clock_control (
        .clk(clk),
        .rst(rst),
        .single_step_mode(switches[7]),
        .step_button(step_button),
        .core_clk(core_clk)
    );

    riscv_pipe #(
        .MEM_FILE(PROGRAM_FILE),
        .IMEM_DEPTH(IMEM_DEPTH),
        .DMEM_DEPTH(DMEM_DEPTH)
    ) cpu (
        .clk(core_clk),
        .rst(rst),
        .switches(switches),
        .leds(leds),
        .halted(core_halted)
    );

endmodule
