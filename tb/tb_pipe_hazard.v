`timescale 1ns/1ps
// Check that forwarding makes an immediately dependent instruction see the new x1 value.
module tb_pipe_hazard;

    reg clk; // Pipeline clock.
    reg rst; // Pipeline reset.
    riscv_pipe #(.MEM_FILE("mem/hazard_test.mem")) dut (
        .clk(clk),
        .rst(rst),
        .switches(8'd0),
        .leds(),
        .halted()
    );

    always #5 clk = ~clk;

    initial begin
        $dumpfile("tb_pipe_hazard.vcd");
        $dumpvars(0, tb_pipe_hazard);
    end

    initial begin
        clk = 0; rst = 1;
        @(negedge clk);
        rst = 0;

        repeat (15) @(negedge clk);

        $display("");
        $display("x1 = %0d (expected 5)", dut.u_decode.regfile[1]);
        $display("x2 = %0d (expected 10)",
                   dut.u_decode.regfile[2]);

        if (dut.u_decode.regfile[2] === 32'd10)
            $display("PASS: forwarding produced x2=10");
        else
            $display("FAIL: x2 is wrong (%0d); forwarding did not complete.",
                       dut.u_decode.regfile[2]);

        $finish;
    end

endmodule
