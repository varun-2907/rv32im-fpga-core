`timescale 1ns/1ps
module tb_pipe_load;
    reg clk; // Pipeline clock.
    reg rst; // Pipeline reset.
    riscv_pipe #(.MEM_FILE("mem/load_test.mem")) dut (.clk(clk), .rst(rst));
    always #5 clk = ~clk;

    initial begin
        $dumpfile("tb_pipe_load.vcd");
        $dumpvars(0, tb_pipe_load);
        clk = 0; rst = 1;
        @(negedge clk); rst = 0;
        repeat (25) @(negedge clk);

        $display("x1=%0d x2=%0d x3=%0d x4=%0d mem[5]=%0d",
            dut.u_decode.regfile[1], dut.u_decode.regfile[2],
            dut.u_decode.regfile[3], dut.u_decode.regfile[4],
            dut.u_memory.dmem[5]);

        if (dut.u_decode.regfile[3] === 32'd42 &&
            dut.u_decode.regfile[4] === 32'd84 &&
            dut.u_memory.dmem[5] === 32'd42)
            $display("PASS: load-use, store, and memory forwarding behavior");
        else
            $display("FAIL: load-use pipeline behavior");
        $finish;
    end
endmodule
