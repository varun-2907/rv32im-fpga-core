`timescale 1ns/1ps
module tb_execute;

    reg  [31:0] RS1Data_E, RS2Data_E, Imm_E, PC_E; // Test operands and instruction PC.
    reg         ALUSrc_E; // Select immediate operand.
    reg  [4:0]  ALUCtrl_E;// Select execute operation.
    wire [31:0] ALUResult_E, BranchTarget_E; // Observed execute outputs.
    wire        Zero_E, BranchTaken_E;       // Observed comparison outputs.

    integer errors;

    execute dut (
        .RS1Data_E(RS1Data_E), .RS2Data_E(RS2Data_E), .Imm_E(Imm_E),
        .ALUSrc_E(ALUSrc_E), .ALUCtrl_E(ALUCtrl_E), .PC_E(PC_E),
        .BranchFunct3_E(3'b000), .Branch_E(1'b0), .Jump_E(1'b0),
        .Jalr_E(1'b0), .UsePC_E(1'b0), .UseZero_E(1'b0),
        .ALUResult_E(ALUResult_E), .Zero_E(Zero_E),
        .BranchTaken_E(BranchTaken_E), .BranchTarget_E(BranchTarget_E)
    );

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
        $dumpfile("tb_execute.vcd");
        $dumpvars(0, tb_execute);
    end

    initial begin
        errors = 0;

        // An immediate-add should add the 12-bit value to x0.
        RS1Data_E = 0; RS2Data_E = 0; Imm_E = 5; ALUSrc_E = 1; ALUCtrl_E = 3'b000; PC_E = 0;
        #1; check("addi result", ALUResult_E, 32'd5);

        // Register operands should produce 5 + 10.
        RS1Data_E = 5; RS2Data_E = 10; ALUSrc_E = 0; ALUCtrl_E = 3'b000;
        #1; check("add result", ALUResult_E, 32'd15);

        // Subtraction should preserve the signed 32-bit result.
        ALUCtrl_E = 3'b001;
        #1; check("sub result", ALUResult_E, -32'd5);

        // Multiplication should retain the lower 32 product bits.
        ALUCtrl_E = 3'b010;
        #1; check("mul result", ALUResult_E, 32'd50);

        // A product wider than 32 bits should wrap.
        RS1Data_E = 32'h0001_0000; RS2Data_E = 32'h0001_0000;
        #1; check("mul overflow wraps", ALUResult_E, 32'd0);

        // Check bitwise logical operations.
        RS1Data_E = 32'd20; RS2Data_E = 32'd20;
        ALUSrc_E = 0; ALUCtrl_E = 3'b011;
        #1; check("and result", ALUResult_E, 32'd20);

        RS1Data_E = 32'd20; RS2Data_E = 32'd10;
        ALUCtrl_E = 3'b100;
        #1; check("or result", ALUResult_E, 32'd30);

        RS1Data_E = 32'd30; RS2Data_E = 32'd30;
        ALUCtrl_E = 3'b101;
        #1; check("xor result", ALUResult_E, 32'd0);

        // Load addressing should add the signed immediate to the base.
        RS1Data_E = 100; Imm_E = 8; ALUSrc_E = 1; ALUCtrl_E = 3'b000;
        #1; check("lw address calc", ALUResult_E, 32'd108);

        // Equal operands should meet the branch condition.
        RS1Data_E = 7; RS2Data_E = 7; ALUSrc_E = 0; ALUCtrl_E = 3'b001;
        #1;
        if (Zero_E !== 1'b1) begin
            $display("FAIL: beq-equal Zero_E=%b expected=1", Zero_E);
            errors = errors + 1;
        end else begin
            $display("PASS: beq-equal Zero_E=1");
        end

        // Unequal operands should fail the branch condition.
        RS1Data_E = 7; RS2Data_E = 9;
        #1;
        if (Zero_E !== 1'b0) begin
            $display("FAIL: beq-not-equal Zero_E=%b expected=0", Zero_E);
            errors = errors + 1;
        end else begin
            $display("PASS: beq-not-equal Zero_E=0");
        end

        // A branch target uses the current PC plus its signed offset.
        PC_E = 24; Imm_E = -32'd8;
        #1; check("branch target calc", BranchTarget_E, 32'd16);

        if (errors == 0)
            $display("\n=== EXECUTE TESTBENCH: ALL TESTS PASSED ===");
        else
            $display("\n=== EXECUTE TESTBENCH: %0d TEST(S) FAILED ===", errors);

        $finish;
    end

endmodule
