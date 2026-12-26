`timescale 1ns/1ps
// Connect the processor stages in one clock cycle for the single-cycle implementation.
module riscv_top #(
    parameter MEM_FILE = "mem/program_top.mem" // Instruction image for the fetch stage.
)(
    input wire clk,  // Single-cycle clock.
    input wire rst,  // Active-high reset.
    output reg halted // Stops the PC and marks the halt state.
);

    // Fetch and decode
    wire [31:0] PC_F;          // Current fetch address.
    wire [31:0] Instr_F;       // Instruction read at PC_F.
    wire [31:0] PCPlus4_F;     // Sequential next fetch address.
    wire        PCSrc_F;       // Select branch or jump target.
    wire [31:0] BranchTarget_F;// Fetch redirect destination.

    // Decode outputs
    wire [31:0] RS1Data_D, RS2Data_D, Imm_D; // Decode operands and immediate.
    wire [4:0]  RS1_D, RS2_D, RD_D;          // Decode register indices.
    wire        RegWrite_D, ALUSrc_D, MemRead_D, MemWrite_D, MemToReg_D, Branch_D; // Decode controls.
    wire        Jump_D, Jalr_D, UsePC_D, UseZero_D; // Decode control-flow controls.
    wire [2:0]  BranchFunct3_D; // Branch comparison operation.
    wire [2:0]  MemFunct3_D;    // Memory access operation.
    wire [4:0]  ALUCtrl_D;      // ALU operation.
    wire        Illegal_D, Halt_D, AccessFault_M, TargetMisaligned_E; // Stop conditions.

    // Execute outputs
    wire [31:0] ALUResult_E, BranchTarget_E; // Execute result and destination.
    wire        Zero_E, BranchTaken_E;      // Execute status flags.

    // Memory outputs
    wire [31:0] ReadData_M; // Memory read result.

    // Writeback values returned to decode
    wire [31:0] WriteData_W; // Final register value.
    wire        RegWrite_W;  // Final register-write enable.
    wire [4:0]  RD_W;        // Final destination register.

    assign PCSrc_F        = !TargetMisaligned_E && (Jump_D | Jalr_D | BranchTaken_E);
    assign BranchTarget_F = BranchTarget_E;

    always @(posedge clk or posedge rst) begin
        if (rst)
            halted <= 1'b0;
        else if (Illegal_D || Halt_D || AccessFault_M || TargetMisaligned_E)
            halted <= 1'b1;
    end

    fetch #(
        .MEM_FILE(MEM_FILE)
    ) u_fetch (
        .clk_F(clk),
        .rst_F(rst),
        .stall_F(halted),
        .PCSrc_F(PCSrc_F),
        .BranchTarget_F(BranchTarget_F),
        .PC_F(PC_F),
        .Instr_F(Instr_F),
        .PCPlus4_F(PCPlus4_F)
    );

    decode u_decode (
        .clk_D(clk),
        .rst_D(rst),
        .Instr_D(Instr_F),         // IF -> ID, same cycle (no IF/ID reg)
        .RegWrite_W(RegWrite_W),  // WB -> ID write port, same cycle
        .RD_W(RD_W),
        .WriteData_W(WriteData_W),
        .RS1Data_D(RS1Data_D),
        .RS2Data_D(RS2Data_D),
        .Imm_D(Imm_D),
        .RS1_D(RS1_D),
        .RS2_D(RS2_D),
        .RD_D(RD_D),
        .RegWrite_D(RegWrite_D),
        .ALUSrc_D(ALUSrc_D),
        .MemRead_D(MemRead_D),
        .MemWrite_D(MemWrite_D),
        .MemToReg_D(MemToReg_D),
        .Branch_D(Branch_D),
        .BranchFunct3_D(BranchFunct3_D),
        .MemFunct3_D(MemFunct3_D),
        .Illegal_D(Illegal_D),
        .Halt_D(Halt_D),
        .Jump_D(Jump_D),
        .Jalr_D(Jalr_D),
        .UsePC_D(UsePC_D),
        .UseZero_D(UseZero_D),
        .ALUCtrl_D(ALUCtrl_D)
    );

    execute u_execute (
        .RS1Data_E(RS1Data_D),     // ID -> EX, same cycle (no ID/EX reg)
        .RS2Data_E(RS2Data_D),
        .Imm_E(Imm_D),
        .ALUSrc_E(ALUSrc_D),
        .ALUCtrl_E(ALUCtrl_D),
        .PC_E(PC_F),               // PC travels through for branch target calc
        .BranchFunct3_E(BranchFunct3_D),
        .Branch_E(Branch_D),
        .Jump_E(Jump_D),
        .Jalr_E(Jalr_D),
        .UsePC_E(UsePC_D),
        .UseZero_E(UseZero_D),
        .DivResult_E(32'd0),
        .ALUResult_E(ALUResult_E),
        .Zero_E(Zero_E),
        .BranchTaken_E(BranchTaken_E),
        .TargetMisaligned_E(TargetMisaligned_E),
        .BranchTarget_E(BranchTarget_E)
    );

    memory_stage #(
        .MEM_DEPTH(256)
    ) u_memory (
        .clk_M(clk),
        .rst_M(rst),
        .MemRead_M(MemRead_D),     // ID control signal, still valid this cycle
        .MemWrite_M(MemWrite_D),
        .ALUResult_M(ALUResult_E), // EX -> MEM, same cycle (no EX/MEM reg)
        .WriteData_M(RS2Data_D),   // store data = rs2 value, passed straight through
        .MemFunct3_M(MemFunct3_D),
        .Switches_M(8'd0),
        .ReadData_M(ReadData_M),
        .LEDs_M(),
        .AccessFault_M(AccessFault_M)
    );

    writeback u_writeback (
        .MemToReg_W(MemToReg_D),   // ID control signal, still valid this cycle
        .ALUResult_W(ALUResult_E),
        .ReadData_W(ReadData_M),   // MEM -> WB, same cycle (no MEM/WB reg)
        .RegWrite_W_in(RegWrite_D && !AccessFault_M),
        .RD_W_in(RD_D),
        .WriteData_W(WriteData_W),
        .RegWrite_W(RegWrite_W),
        .RD_W(RD_W)
    );

endmodule
