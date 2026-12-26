`timescale 1ns/1ps
module tb_fpga_io;
    reg clk;       // Clock driving the FPGA top and processor.
    reg reset_n;   // Active-low reset input.
    reg [7:0] switches; // Switch values supplied to MMIO.
    wire [7:0] leds;    // LED register value observed by the test.
    integer errors;     // Count of failed FPGA I/O checks.

    rv32im_fpga_top #(
        .PROGRAM_FILE("mem/fpga_io_test.mem"),
        .IMEM_DEPTH(64),
        .DMEM_DEPTH(64),
        .BOARD_CLK_HZ(100),
        .SLOW_CORE_HZ(50),
        .DEBOUNCE_CYCLES(3)
    ) dut (
        .clk(clk),
        .reset_n(reset_n),
        .switches(switches),
        .step_button(1'b0),
        .leds(leds),
        .core_halted()
    );

    always #5 clk = ~clk;

    initial begin
        $dumpfile("tb_fpga_io.vcd");
        $dumpvars(0, tb_fpga_io);
        clk = 0;
        reset_n = 0;
        switches = 8'h5A;
        errors = 0;
        repeat (2) @(negedge clk);
        reset_n = 1;

        repeat (100) @(negedge clk);
        if (leds === 8'hA5 &&
            dut.cpu.u_decode.regfile[4] === 32'h0000005A &&
            dut.cpu.u_decode.regfile[9] === 32'd33)
            $display("PASS: FPGA wrapper switches and LED MMIO");
        else begin
            $display("FAIL: FPGA wrapper leds=%h switches_read=%h div=%0d",
                leds, dut.cpu.u_decode.regfile[4], dut.cpu.u_decode.regfile[9]);
            errors = errors + 1;
        end
        if (errors == 0)
            $display("PASS: FPGA wrapper LED and switch I/O");
        $finish;
    end
endmodule
