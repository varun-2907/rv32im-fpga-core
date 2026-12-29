`timescale 1ns/1ps
// Run the interactive program on the pipelined core and print its final state.
module tb_pipe_quick;

    reg clk;       // Pipeline clock.
    reg rst;       // Active-high reset.
    wire halted;   // Pipeline halt or fault status.
    wire [7:0] leds;
    integer i;     // Register and memory index for printing final state.
    integer cycles;

    riscv_pipe #(.MEM_FILE("mem/quick_program.mem")) dut (
        .clk(clk),
        .rst(rst),
        .switches(8'd0),
        .leds(leds),
        .halted(halted)
    );

    always #5 clk = ~clk;

    initial begin
        $dumpfile("quick_program.vcd");
        $dumpvars(0, tb_pipe_quick);
    end

    initial begin
        clk = 0;
        rst = 1;
        @(negedge clk);
        rst = 0;

        cycles = 0;
        while (halted !== 1'b1) begin
            @(negedge clk);
            cycles = cycles + 1;
            if (cycles >= 2000)
                $fatal(1, "pipeline did not halt within 2000 cycles");
        end

        // Allow older instructions to finish writeback after the halt is detected.
        repeat (3) @(negedge clk);

        $display("");
        $display("===== FINAL REGISTER STATE =====");
        for (i = 0; i < 32; i = i + 1) begin
            $display("x%0d = %0d (0x%0h)", i, dut.u_decode.regfile[i],
                     dut.u_decode.regfile[i]);
        end
        $display("===== FIRST 8 DATA MEMORY WORDS =====");
        for (i = 0; i < 8; i = i + 1) begin
            $display("mem[%0d] = %0d (0x%0h)", i, dut.u_memory.dmem[i],
                     dut.u_memory.dmem[i]);
        end
        $display("LEDs = 0x%0h", leds);

        $display("");
        $display("SIMULATION_DONE -- waveform ready: quick_program.vcd");
        $display("PASS");
        $finish;
    end

endmodule
