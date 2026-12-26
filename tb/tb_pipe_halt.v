`timescale 1ns/1ps
module tb_pipe_halt;
    reg clk;     // Pipeline clock.
    reg rst;     // Pipeline reset.
    wire halted; // High after ECALL or EBREAK stops the core.
    riscv_pipe #(.MEM_FILE("mem/halt_test.mem")) dut (
        .clk(clk), .rst(rst), .switches(8'd0),
        .leds(), .halted(halted)
    );
    always #5 clk = ~clk;

    initial begin
        $dumpfile("tb_pipe_halt.vcd");
        $dumpvars(0, tb_pipe_halt);
        clk = 0;
        rst = 1;
        @(negedge clk);
        rst = 0;
        repeat (20) @(negedge clk);
        if (halted && dut.u_decode.regfile[1] === 32'd1)
            $display("PASS: ECALL halts execution and suppresses younger instructions");
        else
            $display("FAIL: ECALL halt state or pipeline flush failed");
        $finish;
    end
endmodule
