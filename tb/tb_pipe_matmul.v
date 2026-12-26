`timescale 1ns/1ps
module tb_pipe_matmul;
    reg clk;
    reg rst;
    integer errors;
    riscv_pipe #(.MEM_FILE("mem/matmul_test.mem")) dut (
        .clk(clk),
        .rst(rst),
        .switches(8'd0),
        .leds(),
        .halted()
    );
    always #5 clk = ~clk;

    task check_word;
        input integer index;
        input [31:0] expected;
        begin
            if (dut.u_memory.dmem[index] !== expected) begin
                $display("FAIL: dmem[%0d] got=%0d expected=%0d", index,
                         dut.u_memory.dmem[index], expected);
                errors = errors + 1;
            end
        end
    endtask

    initial begin
        $dumpfile("tb_pipe_matmul.vcd");
        $dumpvars(0, tb_pipe_matmul);
        errors = 0;
        clk = 0;
        rst = 1;
        @(negedge clk);
        rst = 0;
        repeat (1500) @(negedge clk);

        if (!dut.halted) begin
            $display("FAIL: matrix multiplication did not reach ECALL");
            errors = errors + 1;
        end

        check_word(8, 32'd19);
        check_word(9, 32'd22);
        check_word(10, 32'd43);
        check_word(11, 32'd50);

        if (errors == 0)
            $display("PASS: pipelined 2x2 matrix multiplication");
        else
            $display("FAIL: %0d matrix multiplication check(s) failed", errors);
        $finish;
    end
endmodule
