`timescale 1ns/1ps
module tb_execute_random;
    reg [31:0] RS1Data_E, RS2Data_E, Imm_E, PC_E; // Execute-stage operands and address.
    reg ALUSrc_E;        // Select immediate operand.
    reg [4:0] ALUCtrl_E; // Select arithmetic operation.
    wire [31:0] ALUResult_E, BranchTarget_E; // Execute result and control target.
    wire Zero_E, BranchTaken_E, TargetMisaligned_E; // Execute status signals.

    integer i, errors;
    reg [31:0] lfsr;
    reg [31:0] expected;
    reg signed [32:0] mul_a;
    reg signed [32:0] mul_b;
    reg signed [65:0] mul_full;

    execute dut (
        .RS1Data_E(RS1Data_E), .RS2Data_E(RS2Data_E), .Imm_E(Imm_E),
        .ALUSrc_E(ALUSrc_E), .ALUCtrl_E(ALUCtrl_E), .PC_E(PC_E),
        .BranchFunct3_E(3'b000), .Branch_E(1'b0), .Jump_E(1'b0),
        .Jalr_E(1'b0), .UsePC_E(1'b0), .UseZero_E(1'b0),
        .DivResult_E(32'd0), .ALUResult_E(ALUResult_E), .Zero_E(Zero_E),
        .BranchTaken_E(BranchTaken_E),
        .TargetMisaligned_E(TargetMisaligned_E),
        .BranchTarget_E(BranchTarget_E)
    );

    function [31:0] add32;
        input [31:0] a, b;
        begin add32 = a + b; end
    endfunction

    task check_case;
        input [4:0] op;
        begin
            ALUCtrl_E = op;
            ALUSrc_E = 1'b0;
            RS1Data_E = lfsr;
            lfsr = (lfsr << 13) ^ (lfsr >> 17) ^ 32'h9e3779b9;
            RS2Data_E = lfsr;
            lfsr = (lfsr << 7) ^ (lfsr >> 21) ^ 32'h85ebca6b;
            #1;

            case (op)
                5'd0: expected = add32(RS1Data_E, RS2Data_E);
                5'd1: expected = RS1Data_E - RS2Data_E;
                5'd2: expected = RS1Data_E * RS2Data_E;
                5'd3: expected = RS1Data_E & RS2Data_E;
                5'd4: expected = RS1Data_E | RS2Data_E;
                5'd5: expected = RS1Data_E ^ RS2Data_E;
                5'd6: expected = RS1Data_E << RS2Data_E[4:0];
                5'd7: expected = RS1Data_E >> RS2Data_E[4:0];
                5'd8: expected = $signed(RS1Data_E) >>> RS2Data_E[4:0];
                5'd9: expected = ($signed(RS1Data_E) < $signed(RS2Data_E)) ? 32'd1 : 32'd0;
                5'd10: expected = (RS1Data_E < RS2Data_E) ? 32'd1 : 32'd0;
                5'd11: begin
                    mul_a = {RS1Data_E[31], RS1Data_E};
                    mul_b = {RS2Data_E[31], RS2Data_E};
                    mul_full = mul_a * mul_b;
                    expected = mul_full[63:32];
                end
                5'd12: begin
                    mul_a = {RS1Data_E[31], RS1Data_E};
                    mul_b = {1'b0, RS2Data_E};
                    mul_full = mul_a * mul_b;
                    expected = mul_full[63:32];
                end
                5'd13: begin
                    mul_a = {1'b0, RS1Data_E};
                    mul_b = {1'b0, RS2Data_E};
                    mul_full = mul_a * mul_b;
                    expected = mul_full[63:32];
                end
                default: expected = 32'd0;
            endcase

            if (ALUResult_E !== expected) begin
                $display("FAIL: random ALU op=%0d a=%h b=%h got=%h expected=%h",
                         op, RS1Data_E, RS2Data_E, ALUResult_E, expected);
                errors = errors + 1;
            end
        end
    endtask

    initial begin
        $dumpfile("tb_execute_random.vcd");
        $dumpvars(0, tb_execute_random);
        errors = 0;
        lfsr = 32'h1bad_f00d;
        RS1Data_E = 0;
        RS2Data_E = 0;
        Imm_E = 0;
        PC_E = 0;
        ALUSrc_E = 0;

        for (i = 0; i < 200; i = i + 1)
            check_case(i % 14);

        if (errors == 0)
            $display("PASS: 200 randomized integer ALU comparisons");
        else
            $display("FAIL: %0d randomized integer ALU check(s) failed", errors);
        $finish;
    end
endmodule
