`timescale 1ns/1ps
module tb_pipe_nested_loop;
    reg clk;     // Pipeline clock.
    reg rst;     // Pipeline reset.
    wire halted; // Indicates the nested-loop program stopped.

    riscv_pipe #(.MEM_FILE("mem/nested_loop_test.mem")) dut (
        .clk(clk),
        .rst(rst),
        .switches(8'd0),
        .leds(),
        .halted(halted)
    );
    always #5 clk = ~clk;

    initial begin
        $dumpfile("tb_pipe_nested_loop.vcd");
        $dumpvars(0, tb_pipe_nested_loop);
        clk = 0;
        rst = 1;
        @(negedge clk);
        rst = 0;
        repeat (275) @(negedge clk);

        if (!halted) begin
            $display("FAIL: nested loop did not reach ECALL");
        end else if (dut.u_decode.regfile[3] !== 32'd9) begin
            $display("FAIL: nested loop count got=%0d expected=9",
                     dut.u_decode.regfile[3]);
        end else begin
            $display("PASS: nested loop completed 3x3 iterations and halted");
        end
        $finish;
    end
endmodule
