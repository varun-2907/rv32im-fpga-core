`timescale 1ns/1ps
module tb_riscv_top_smoke;

    reg clk; // Top-level smoke-test clock.
    reg rst; // Top-level smoke-test reset.

    riscv_top dut (.clk(clk), .rst(rst));

    always #5 clk = ~clk;

    initial begin
        $dumpfile("tb_riscv_top_smoke.vcd");
        $dumpvars(0, tb_riscv_top_smoke);
    end

    initial begin
        clk = 0; rst = 1;
        @(negedge clk);
        rst = 0;
        repeat (10) @(negedge clk);
        $display("=== TOP-LEVEL ELABORATION/SMOKE TEST: RAN WITHOUT ERROR ===");
        $finish;
    end

endmodule
