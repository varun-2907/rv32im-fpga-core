`timescale 1ns/1ps
module tb_pipe_nohazard;
    reg clk; // Pipeline clock.
    reg rst; // Pipeline reset.
    riscv_pipe #(.MEM_FILE("mem/nohazard_test.mem")) dut (.clk(clk), .rst(rst));
    always #5 clk = ~clk;
    initial begin
        $dumpfile("tb_pipe_nohazard.vcd");
        $dumpvars(0, tb_pipe_nohazard);
        clk = 0; rst = 1;
        @(negedge clk); rst = 0;
        repeat (25) @(negedge clk);
        $display("x1=%0d x2=%0d x3=%0d x4=%0d x5=%0d (expect 5,10,1,2,50)",
            dut.u_decode.regfile[1], dut.u_decode.regfile[2],
            dut.u_decode.regfile[3], dut.u_decode.regfile[4], dut.u_decode.regfile[5]);
        if (dut.u_decode.regfile[1] === 32'd5 &&
            dut.u_decode.regfile[2] === 32'd10 &&
            dut.u_decode.regfile[3] === 32'd1 &&
            dut.u_decode.regfile[4] === 32'd2 &&
            dut.u_decode.regfile[5] === 32'd50)
            $display("PASS: no-hazard arithmetic pipeline");
        else
            $display("FAIL: no-hazard arithmetic pipeline");
        $finish;
    end
endmodule
