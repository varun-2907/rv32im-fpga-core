`timescale 1ns/1ps
module tb_fetch;

    reg clk_F;       // Fetch-stage clock.
    reg rst_F;       // Reset signal for the program counter.
    reg stall_F;     // Holds the fetch stage when high.
    reg PCSrc_F;     // Redirects fetch when high.
    reg [31:0] BranchTarget_F; // Address selected by PCSrc_F.
    wire [31:0] PC_F;          // Current fetched address.
    wire [31:0] Instr_F;       // Instruction read at PC_F.
    wire [31:0] PCPlus4_F;     // Sequential next address.

    integer errors; // Count of failed fetch checks.
    reg [31:0] expected_instr [0:9]; // Instruction words expected for the walk test.

    fetch dut (
        .clk_F(clk_F), .rst_F(rst_F), .stall_F(stall_F),
        .PCSrc_F(PCSrc_F), .BranchTarget_F(BranchTarget_F),
        .PC_F(PC_F), .Instr_F(Instr_F), .PCPlus4_F(PCPlus4_F)
    );

    always #5 clk_F = ~clk_F;

    initial begin
        expected_instr[0] = 32'h00500093;
        expected_instr[1] = 32'h00A00113;
        expected_instr[2] = 32'h002081B3;
        expected_instr[3] = 32'h40208233;
        expected_instr[4] = 32'h022081B3;
        expected_instr[5] = 32'h0020A023;
        expected_instr[6] = 32'h0000A183;
    end

    task check_instr(input [31:0] exp);
        begin
            if (Instr_F !== exp) begin
                $display("FAIL: PC=%0d Instr_F=%h expected=%h", PC_F, Instr_F, exp);
                errors = errors + 1;
            end else begin
                $display("PASS: PC=%0d Instr_F=%h", PC_F, Instr_F);
            end
        end
    endtask

    initial begin
        $dumpfile("tb_fetch.vcd");
        $dumpvars(0, tb_fetch);
    end

    integer i;
    initial begin
        errors = 0;
        clk_F = 0; rst_F = 1; stall_F = 0; PCSrc_F = 0; BranchTarget_F = 0;
        @(negedge clk_F);
        rst_F = 0;

        // Walk through the first several instructions.
        for (i = 0; i < 7; i = i + 1) begin
            check_instr(expected_instr[i]);
            @(negedge clk_F);
        end

        // A stalled fetch should keep the program counter unchanged.
        stall_F = 1;
        @(negedge clk_F);
        if (PC_F !== 32'd28) begin
            $display("FAIL: stall did not hold PC, PC_F=%0d (expected 28)", PC_F);
            errors = errors + 1;
        end else begin
            $display("PASS: stall held PC at %0d", PC_F);
        end
        stall_F = 0;

        // A taken branch should replace the next program counter.
        PCSrc_F = 1;
        BranchTarget_F = 32'd8;
        @(negedge clk_F);
        PCSrc_F = 0;
        if (PC_F !== 32'd8) begin
            $display("FAIL: branch redirect failed, PC_F=%0d (expected 8)", PC_F);
            errors = errors + 1;
        end else begin
            $display("PASS: branch redirected to PC=%0d", PC_F);
        end

        // Reset should return the processor to the first instruction.
        rst_F = 1;
        @(negedge clk_F);
        rst_F = 0;
        if (PC_F !== 32'd0) begin
            $display("FAIL: reset did not clear PC, PC_F=%0d", PC_F);
            errors = errors + 1;
        end else begin
            $display("PASS: reset cleared PC to 0");
        end

        if (errors == 0)
            $display("\n=== FETCH TESTBENCH: ALL TESTS PASSED ===");
        else
            $display("\n=== FETCH TESTBENCH: %0d TEST(S) FAILED ===", errors);

        $finish;
    end

endmodule
