`timescale 1ns/1ps
module tb_decode;

    reg clk_D;          // Decode/register clock.
    reg rst_D;          // Register-file reset.
    reg [31:0] Instr_D; // Instruction presented for decode.
    reg RegWrite_W;     // Writeback enable from outside the decode stage.
    reg [4:0] RD_W;     // Writeback destination.
    reg [31:0] WriteData_W; // External writeback value.

    wire [31:0] RS1Data_D, RS2Data_D, Imm_D;
    wire [4:0] RS1_D, RS2_D, RD_D;
    wire RegWrite_D, ALUSrc_D, MemRead_D, MemWrite_D, MemToReg_D, Branch_D;
    wire Illegal_D;
    wire [4:0] ALUCtrl_D;

    integer errors;

    decode dut (
        .clk_D(clk_D), .rst_D(rst_D), .Instr_D(Instr_D),
        .RegWrite_W(RegWrite_W), .RD_W(RD_W), .WriteData_W(WriteData_W),
        .RS1Data_D(RS1Data_D), .RS2Data_D(RS2Data_D), .Imm_D(Imm_D),
        .RS1_D(RS1_D), .RS2_D(RS2_D), .RD_D(RD_D),
        .RegWrite_D(RegWrite_D), .ALUSrc_D(ALUSrc_D), .MemRead_D(MemRead_D),
        .MemWrite_D(MemWrite_D), .MemToReg_D(MemToReg_D), .Branch_D(Branch_D),
        .Illegal_D(Illegal_D), .ALUCtrl_D(ALUCtrl_D)
    );

    always #5 clk_D = ~clk_D;

    task check(input [127:0] name, input [31:0] got, input [31:0] exp);
        begin
            if (got !== exp) begin
                $display("FAIL: %0s got=%b expected=%b", name, got, exp);
                errors = errors + 1;
            end else begin
                $display("PASS: %0s = %b", name, got);
            end
        end
    endtask

    initial begin
        $dumpfile("tb_decode.vcd");
        $dumpvars(0, tb_decode);
    end

    initial begin
        errors = 0;
        clk_D = 0; rst_D = 1; RegWrite_W = 0; RD_W = 0; WriteData_W = 0;
        @(negedge clk_D);
        rst_D = 0;

        // Put known values in x5 and x6 so register reads are easy to verify.
        RegWrite_W = 1; RD_W = 5'd5; WriteData_W = 32'd5;
        @(negedge clk_D);
        RD_W = 5'd6; WriteData_W = 32'd10;
        @(negedge clk_D);
        RegWrite_W = 0;

        // Check an immediate instruction.
        Instr_D = 32'h00500093;
        #1;
        check("addi ALUSrc_D", ALUSrc_D, 1'b1);
        check("addi RegWrite_D", RegWrite_D, 1'b1);
        check("addi ALUCtrl_D==ADD", (ALUCtrl_D == 5'd0), 1'b1);
        check("addi Imm_D==5", (Imm_D == 32'd5), 1'b1);

        // Check register operands and the ADD control word.
        Instr_D = 32'h002081B3;
        #1;
        check("add opcode RS1_D==1", RS1_D, 5'd1);
        check("add opcode RS2_D==2", RS2_D, 5'd2);
        check("add opcode RD_D==3", RD_D, 5'd3);
        check("add ALUCtrl_D==ADD", (ALUCtrl_D == 5'd0), 1'b1);
        check("add ALUSrc_D==0", ALUSrc_D, 1'b0);

        // Check SUB decoding.
        Instr_D = 32'h40208233;
        #1;
        check("sub ALUCtrl_D==SUB", (ALUCtrl_D == 5'd1), 1'b1);

        // Check M extension decoding.
        Instr_D = 32'h022081B3;
        #1;
        check("mul ALUCtrl_D==MUL", (ALUCtrl_D == 5'd2), 1'b1);

        // Check store control signals.
        Instr_D = 32'h0020A023;
        #1;
        check("sw MemWrite_D", MemWrite_D, 1'b1);
        check("sw RegWrite_D==0", RegWrite_D, 1'b0);

        // Check load control signals.
        Instr_D = 32'h0000A183;
        #1;
        check("lw MemRead_D", MemRead_D, 1'b1);
        check("lw MemToReg_D", MemToReg_D, 1'b1);
        check("lw RegWrite_D", RegWrite_D, 1'b1);

        // Reserved load/store widths must remain illegal and have no side effects.
        Instr_D = {12'h000, 5'd0, 3'b011, 5'd1, 7'b0000011};
        #1;
        check("reserved load is illegal", Illegal_D, 1'b1);
        check("reserved load has no read", MemRead_D, 1'b0);
        check("reserved load has no writeback", RegWrite_D, 1'b0);
        Instr_D = {7'b0, 5'd1, 5'd0, 3'b011, 5'd0, 7'b0100011};
        #1;
        check("reserved store is illegal", Illegal_D, 1'b1);
        check("reserved store has no memory write", MemWrite_D, 1'b0);

        // FENCE accepts its defined ordering masks but rejects FENCE.I/reserved forms.
        Instr_D = 32'h0FF0000F;
        #1;
        check("base FENCE is legal", Illegal_D, 1'b0);
        Instr_D = 32'h0000100F;
        #1;
        check("FENCE.I is unsupported", Illegal_D, 1'b1);
        Instr_D = 32'h0000008F;
        #1;
        check("FENCE with nonzero rd is illegal", Illegal_D, 1'b1);

        // Check branch decoding and its signed offset.
        Instr_D = 32'hFE209CE3;
        #1;
        check("beq Branch_D", Branch_D, 1'b1);
        check("beq ALUCtrl_D==SUB", (ALUCtrl_D == 5'd1), 1'b1);
        check("beq Imm_D==-8", (Imm_D == -32'd8), 1'b1);

        // Read the values written earlier.
        Instr_D = 32'h000287B3;
        Instr_D = {7'b0000000, 5'd6, 5'd5, 3'b000, 5'd15, 7'b0110011};
        #1;
        check("regread RS1Data_D==5", (RS1Data_D == 32'd5), 1'b1);
        check("regread RS2Data_D==10", (RS2Data_D == 32'd10), 1'b1);

        // Register zero stays zero even when a write is requested.
        RegWrite_W = 1; RD_W = 5'd0; WriteData_W = 32'd99;
        @(negedge clk_D);
        RegWrite_W = 0;
        Instr_D = {7'b0, 5'd1, 5'd0, 3'b0, 5'd1, 7'b0110011};
        #1;
        check("x0 hardwired RS1Data_D==0", (RS1Data_D == 32'd0), 1'b1);

        if (errors == 0)
            $display("\n=== DECODE TESTBENCH: ALL TESTS PASSED ===");
        else
            $display("\n=== DECODE TESTBENCH: %0d TEST(S) FAILED ===", errors);

        $finish;
    end

endmodule
