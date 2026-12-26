`timescale 1ns/1ps
// Run a short end-to-end program and verify the final register and memory values.
module tb_riscv_top;

    reg clk;        // Single-cycle processor clock.
    reg rst;        // Processor reset.
    integer errors; // Count of failed architectural checks.

    riscv_top dut (.clk(clk), .rst(rst));

    always #5 clk = ~clk;

    initial begin
        $dumpfile("tb_riscv_top.vcd");
        $dumpvars(0, tb_riscv_top);
    end

    task check_reg(input [127:0] name, input [4:0] idx, input [31:0] exp);
        reg [31:0] got;
        begin
            got = dut.u_decode.regfile[idx];
            if (got !== exp) begin
                $display("FAIL: %0s (x%0d) got=%0d expected=%0d", name, idx, got, exp);
                errors = errors + 1;
            end else begin
                $display("PASS: %0s (x%0d) = %0d", name, idx, got);
            end
        end
    endtask

    task check_mem(input [127:0] name, input [31:0] word_addr, input [31:0] exp);
        reg [31:0] got;
        begin
            got = dut.u_memory.dmem[word_addr];
            if (got !== exp) begin
                $display("FAIL: %0s (mem word %0d) got=%0d expected=%0d", name, word_addr, got, exp);
                errors = errors + 1;
            end else begin
                $display("PASS: %0s (mem word %0d) = %0d", name, word_addr, got);
            end
        end
    endtask

    initial begin
        errors = 0;
        clk = 0; rst = 1;
        @(negedge clk);
        rst = 0;

        // Six real instructions fit comfortably within this run time.
        repeat (10) @(negedge clk);

        check_reg("x1 (addi)",        5'd1, 32'd5);
        check_reg("x2 (addi)",        5'd2, 32'd10);
        check_reg("x3 (mul)",         5'd3, 32'd50);
        check_mem("mem[0] (sw)",      32'd0, 32'd50);
        check_reg("x4 (lw)",          5'd4, 32'd50);
        check_reg("x5 (add)",         5'd5, 32'd100);

        if (errors == 0)
            $display("\n=== RISCV_TOP ARCHITECTURAL TESTBENCH: ALL TESTS PASSED ===");
        else
            $display("\n=== RISCV_TOP ARCHITECTURAL TESTBENCH: %0d TEST(S) FAILED ===", errors);

        $finish;
    end

endmodule
