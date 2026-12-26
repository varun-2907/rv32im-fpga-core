`timescale 1ns/1ps
module tb_memory_stage;

    reg clk_M;            // Memory-stage clock.
    reg MemRead_M;        // Enables a read.
    reg MemWrite_M;       // Enables a write.
    reg [31:0] ALUResult_M;// Address under test.
    reg [31:0] WriteData_M;// Store value under test.
    wire [31:0] ReadData_M;// Observed load value.

    integer errors;

    memory_stage dut (
        .clk_M(clk_M), .MemRead_M(MemRead_M), .MemWrite_M(MemWrite_M),
        .ALUResult_M(ALUResult_M), .WriteData_M(WriteData_M),
        .MemFunct3_M(3'b010),
        .Switches_M(8'd0),
        .ReadData_M(ReadData_M)
    );

    always #5 clk_M = ~clk_M;

    task check(input [127:0] name, input [31:0] got, input [31:0] exp);
        begin
            if (got !== exp) begin
                $display("FAIL: %0s got=%0d expected=%0d", name, got, exp);
                errors = errors + 1;
            end else begin
                $display("PASS: %0s = %0d", name, got);
            end
        end
    endtask

    initial begin
        $dumpfile("tb_memory_stage.vcd");
        $dumpvars(0, tb_memory_stage);
    end

    initial begin
        errors = 0;
        clk_M = 0; MemRead_M = 0; MemWrite_M = 0; ALUResult_M = 0; WriteData_M = 0;

        // A fresh memory block should contain zeros.
        MemRead_M = 1; ALUResult_M = 32'd0;
        #1; check("initial mem[0]==0", ReadData_M, 32'd0);
        MemRead_M = 0;

        // Store 42 in the first word.
        MemWrite_M = 1; ALUResult_M = 32'd0; WriteData_M = 32'd42;
        @(negedge clk_M);
        MemWrite_M = 0;

        // Reading the first word should return the stored value.
        MemRead_M = 1; ALUResult_M = 32'd0;
        #1; check("readback addr0==42", ReadData_M, 32'd42);
        MemRead_M = 0;

        // Use another word address to confirm indexing.
        MemWrite_M = 1; ALUResult_M = 32'd20; WriteData_M = 32'd777;
        @(negedge clk_M);
        MemWrite_M = 0;

        MemRead_M = 1; ALUResult_M = 32'd20;
        #1; check("readback addr20==777", ReadData_M, 32'd777);

        // A later store should not change earlier memory locations.
        ALUResult_M = 32'd0;
        #1; check("addr0 still 42", ReadData_M, 32'd42);
        MemRead_M = 0;

        // With no read request, the output should be zero rather than stale data.
        #1; check("MemRead=0 forces 0", ReadData_M, 32'd0);

        if (errors == 0)
            $display("\n=== MEMORY TESTBENCH: ALL TESTS PASSED ===");
        else
            $display("\n=== MEMORY TESTBENCH: %0d TEST(S) FAILED ===", errors);

        $finish;
    end

endmodule
