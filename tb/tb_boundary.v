`timescale 1ns/1ps
module tb_boundary;
    reg clk;        // Boundary-test clock.
    reg rst;        // Boundary-test reset.
    integer errors; // Count of failed register checks.

    riscv_pipe #(.MEM_FILE("mem/boundary_test.mem")) dut (
        .clk(clk), .rst(rst), .switches(8'd0),
        .leds(), .halted()
    );
    always #5 clk = ~clk;

    task check_reg;
        input integer index;
        input [31:0] expected;
        begin
            if (dut.u_decode.regfile[index] !== expected) begin
                $display("FAIL: x%0d got=%h expected=%h", index,
                         dut.u_decode.regfile[index], expected);
                errors = errors + 1;
            end
        end
    endtask

    initial begin
        $dumpfile("tb_boundary.vcd");
        $dumpvars(0, tb_boundary);
        clk = 0;
        rst = 1;
        errors = 0;
        @(negedge clk);
        rst = 0;
        repeat (220) @(negedge clk);

        check_reg(1, 32'h8000_0000);
        check_reg(2, 32'hffff_ffff);
        check_reg(3, 32'h8000_0000);
        check_reg(4, 32'd0);
        check_reg(5, 32'd0);
        check_reg(6, 32'h8000_0000);
        check_reg(7, 32'd7);
        check_reg(8, 32'hffff_fffd);
        check_reg(9, 32'hffff_fffe);
        check_reg(10, 32'd1);
        check_reg(13, 32'h0000_0055);
        check_reg(14, 32'd1);
        check_reg(16, 32'd1);

        if (dut.u_memory.dmem[0] !== 32'h0000_0055) begin
            $display("FAIL: boundary memory got=%h expected=00000055",
                     dut.u_memory.dmem[0]);
            errors = errors + 1;
        end

        if (errors == 0)
            $display("PASS: pipeline boundary arithmetic, memory, branches, and halt");
        else
            $display("FAIL: %0d pipeline boundary test(s) failed", errors);
        $finish;
    end
endmodule
