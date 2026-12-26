`timescale 1ns/1ps
module tb_single_cycle_loop;
    reg clk; // Single-cycle-loop clock.
    reg rst; // Single-cycle-loop reset.
    riscv_top #(.MEM_FILE("mem/loop_test.mem")) dut (.clk(clk), .rst(rst));
    always #5 clk = ~clk;

    initial begin
        $dumpfile("tb_single_cycle_loop.vcd");
        $dumpvars(0, tb_single_cycle_loop);
        clk = 0;
        rst = 1;
        @(negedge clk);
        rst = 0;
        repeat (30) @(negedge clk);

        if (dut.u_decode.regfile[1] === 32'd5 &&
            dut.u_decode.regfile[2] === 32'd5 &&
            dut.u_decode.regfile[3] === 32'd10 &&
            dut.u_decode.regfile[4] === 32'd10) begin
            $display("PASS: single-cycle loop completed with x1=5 x2=5 x3=10 x4=10");
        end else begin
            $display("FAIL: single-cycle loop got x1=%0d x2=%0d x3=%0d x4=%0d",
                dut.u_decode.regfile[1], dut.u_decode.regfile[2],
                dut.u_decode.regfile[3], dut.u_decode.regfile[4]);
        end
        $finish;
    end
endmodule
