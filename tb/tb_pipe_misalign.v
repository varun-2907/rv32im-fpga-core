`timescale 1ns/1ps
module tb_pipe_misalign;
    reg clk;     // Pipeline clock.
    reg rst;     // Pipeline reset.
    wire halted; // Stops on a misaligned memory access.
    riscv_pipe #(.MEM_FILE("mem/misalign_test.mem")) dut (
        .clk(clk), .rst(rst), .switches(8'd0),
        .leds(), .halted(halted)
    );
    always #5 clk = ~clk;

    initial begin
        $dumpfile("tb_pipe_misalign.vcd");
        $dumpvars(0, tb_pipe_misalign);
        clk = 0;
        rst = 1;
        @(negedge clk);
        rst = 0;
        repeat (20) @(negedge clk);
        if (halted &&
            dut.u_decode.regfile[2] === 32'd0 &&
            dut.u_decode.regfile[3] === 32'd0)
            $display("PASS: misaligned load halts without committing or executing younger instructions");
        else
            $display("FAIL: misaligned load was not contained");
        $finish;
    end
endmodule
