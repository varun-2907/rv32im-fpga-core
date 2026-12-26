`timescale 1ns/1ps
module tb_pipe_rv32im;
    reg clk;        // Pipeline clock.
    reg rst;        // Pipeline reset.
    integer errors; // Count of failed RV32IM pipeline checks.
    riscv_pipe #(.MEM_FILE("mem/rv32im_test.mem")) dut (.clk(clk), .rst(rst));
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
        $dumpfile("tb_pipe_rv32im.vcd");
        $dumpvars(0, tb_pipe_rv32im);
        errors = 0;
        clk = 0;
        rst = 1;
        @(negedge clk);
        rst = 0;
        repeat (300) @(negedge clk);

        check_reg(3, 32'd5);
        check_reg(4, 32'd1);
        check_reg(5, 32'd0);
        check_reg(6, 32'h7FFF_FFFA);
        check_reg(7, 32'hFFFF_FFFA);
        check_reg(8, 32'hFFFF_FFC4);
        check_reg(9, 32'hFFFF_FFFF);
        check_reg(10, 32'hFFFF_FFFF);
        check_reg(11, 32'd4);
        check_reg(12, 32'hFFFF_FFFE);
        check_reg(13, 32'hFFFF_FFFE);
        check_reg(14, 32'hFFFF_FFFF);
        check_reg(15, 32'hFFFF_FFF4);
        check_reg(16, 32'h1234_5000);
        check_reg(17, 32'hFFFF_FFF4);
        check_reg(18, 32'h0000_00F4);
        check_reg(19, 32'hFFFF_FFF4);
        check_reg(20, 32'h0000_FFF4);
        check_reg(21, 32'd5);
        check_reg(22, 32'd5);
        check_reg(24, 32'h8000_0000);
        check_reg(27, 32'd0);
        check_reg(26, dut.u_decode.regfile[25]);
        check_reg(29, dut.u_decode.regfile[28]);

        if (dut.u_memory.dmem[0] !== 32'h0005_05F4) begin
            $display("FAIL: mem[0] got=%h expected=000505f4", dut.u_memory.dmem[0]);
            errors = errors + 1;
        end

        if (errors == 0)
            $display("PASS: pipelined RV32IM arithmetic, branches, jumps, and memory");
        else
            $display("FAIL: %0d pipelined RV32IM test(s) failed", errors);
        $finish;
    end
endmodule
