`timescale 1ns/1ps
module tb_pipe_control_misalign;
    reg clk;                 // Shared test clock.
    reg rst;                 // Shared reset.
    wire jump_halted;        // HALT status of the jump-misalignment core.
    wire branch_halted;      // HALT status of the branch-misalignment core.

    riscv_pipe #(.MEM_FILE("mem/misalign_jump_test.mem")) jump_dut (
        .clk(clk), .rst(rst), .switches(8'd0),
        .leds(), .halted(jump_halted)
    );
    riscv_pipe #(.MEM_FILE("mem/misalign_branch_test.mem")) branch_dut (
        .clk(clk), .rst(rst), .switches(8'd0),
        .leds(), .halted(branch_halted)
    );

    always #5 clk = ~clk;

    initial begin
        $dumpfile("tb_pipe_control_misalign.vcd");
        $dumpvars(0, tb_pipe_control_misalign);
        clk = 0;
        rst = 1;
        @(negedge clk);
        rst = 0;
        repeat (16) @(negedge clk);

        if (jump_halted !== 1'b1 ||
            jump_dut.u_decode.regfile[1] !== 32'd0 ||
            jump_dut.u_decode.regfile[2] !== 32'd0)
            $fatal(1, "misaligned JAL was not halted and squashed");

        if (branch_halted !== 1'b1 ||
            branch_dut.u_decode.regfile[3] !== 32'd0)
            $fatal(1, "misaligned taken branch was not halted");

        $display("PASS: misaligned JAL and taken branch halt without committing faulting/younger instructions");
        $finish;
    end
endmodule
