`timescale 1ns/1ps
module tb_reset;
    reg clk;        // Reset-test clock.
    reg rst;        // Reset signal under test.
    integer errors; // Count of failed reset checks.

    riscv_pipe #(.MEM_FILE("mem/halt_test.mem")) dut (
        .clk(clk), .rst(rst), .switches(8'd0),
        .leds(), .halted()
    );
    always #5 clk = ~clk;

    task check_zero;
        input [127:0] name;
        input [31:0] value;
        begin
            if (value !== 32'd0) begin
                $display("FAIL: %0s got=%h expected=00000000", name, value);
                errors = errors + 1;
            end
        end
    endtask

    initial begin
        $dumpfile("tb_reset.vcd");
        $dumpvars(0, tb_reset);
        clk = 0;
        rst = 1;
        errors = 0;
        repeat (3) @(negedge clk);

        check_zero("PC", dut.PC_F);
        check_zero("IF/ID PC", dut.PC_D_reg);
        check_zero("ID/EX RS1", dut.RS1Data_E_reg);
        check_zero("ID/EX RS2", dut.RS2Data_E_reg);
        check_zero("ID/EX immediate", dut.Imm_E_reg);
        check_zero("EX/MEM ALU result", dut.ALUResult_M_reg);
        check_zero("EX/MEM branch target", dut.BranchTarget_M_reg);
        check_zero("MEM/WB ALU result", dut.ALUResult_W_reg);
        check_zero("MEM/WB read data", dut.ReadData_W_reg);

        rst = 0;
        repeat (30) @(negedge clk);
        rst = 1;
        repeat (2) @(negedge clk);

        if (dut.u_decode.regfile[0] !== 32'd0 ||
            dut.u_memory.LEDs_M !== 8'd0 ||
            dut.halted !== 1'b0) begin
            $display("FAIL: reset did not restore core-visible state");
            errors = errors + 1;
        end

        if (errors == 0)
            $display("PASS: pipeline reset clears stage and control state");
        else
            $display("FAIL: %0d pipeline reset check(s) failed", errors);
        $finish;
    end
endmodule
