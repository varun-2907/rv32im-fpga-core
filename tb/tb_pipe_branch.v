`timescale 1ns/1ps
module tb_pipe_branch;
    reg clk; // Pipeline clock.
    reg rst; // Pipeline reset.
    riscv_pipe #(.MEM_FILE("mem/branch_test.mem")) dut (.clk(clk), .rst(rst));
    always #5 clk = ~clk;

    initial begin
        $dumpfile("tb_pipe_branch.vcd");
        $dumpvars(0, tb_pipe_branch);
        clk = 0; rst = 1;
        @(negedge clk); rst = 0;
        repeat (100) @(negedge clk);

        $display("x1=%0d x2=%0d x3=%0d x4=%0d x5=%0d x6=%0d x7=%0d",
            dut.u_decode.regfile[1], dut.u_decode.regfile[2],
            dut.u_decode.regfile[3], dut.u_decode.regfile[4],
            dut.u_decode.regfile[5], dut.u_decode.regfile[6],
            dut.u_decode.regfile[7]);

        if (dut.u_decode.regfile[3] === 32'd0 &&
            dut.u_decode.regfile[4] === 32'd0 &&
            dut.u_decode.regfile[5] === 32'd7 &&
            dut.u_decode.regfile[6] === 32'd0 &&
            dut.u_decode.regfile[7] === 32'd8)
            $display("PASS: taken branches flush wrong-path instructions");
        else
            $display("FAIL: branch flush behavior");
        $finish;
    end
endmodule
