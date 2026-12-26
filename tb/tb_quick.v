`timescale 1ns/1ps
// Run the program assembled by run.py and print the register state for a quick check.
module tb_quick;

    reg clk;     // Simulation clock.
    reg rst;     // Processor reset.
    integer i;   // Register index for printing final state.

    riscv_top #(.MEM_FILE("mem/quick_program.mem")) dut (.clk(clk), .rst(rst));

    always #5 clk = ~clk;

    initial begin
        $dumpfile("quick_program.vcd");
        $dumpvars(0, tb_quick);
    end

    initial begin
        clk = 0; rst = 1;
        @(negedge clk);
        rst = 0;

        // Leave enough time for short programs and simple loops.
        repeat (60) @(negedge clk);

        $display("");
        $display("===== FINAL REGISTER STATE =====");
        for (i = 0; i < 32; i = i + 1) begin
            $display("x%0d = %0d (0x%0h)", i, dut.u_decode.regfile[i], dut.u_decode.regfile[i]);
        end
        $display("===== FIRST 8 DATA MEMORY WORDS =====");
        for (i = 0; i < 8; i = i + 1) begin
            $display("mem[%0d] = %0d (0x%0h)", i, dut.u_memory.dmem[i], dut.u_memory.dmem[i]);
        end

        $display("");
        $display("SIMULATION_DONE -- waveform ready: quick_program.vcd");
        $finish;
    end

endmodule
