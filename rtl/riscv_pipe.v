`timescale 1ns/1ps
// Five-stage RV32IM pipeline with forwarding, division, stalls, MMIO, and branch flushing.
module riscv_pipe #(
    parameter MEM_FILE = "mem/program_top.mem", // Instruction-memory filename loaded by the fetch stage.
    parameter IMEM_DEPTH = 256,             // Number of 32-bit words available in instruction memory.
    parameter DMEM_DEPTH = 256,             // Number of 32-bit words available in data memory.
    parameter DMEM_FILE = ""                 // Optional data-memory initialization image.
)(
    input wire clk,          // Shared pipeline clock.
    input wire rst,          // Active-high reset that clears pipeline state.
    input wire [7:0] switches,// Board switch values exposed through memory-mapped I/O.
    output wire [7:0] leds,  // LED register value driven by memory-mapped I/O.
    output wire halted       // High once the pipeline stops on halt or an error.
);

    // Instruction fetch
    wire [31:0] PC_F;          // Address of the instruction currently fetched.
    wire [31:0] Instr_F;       // 32-bit instruction word from instruction memory.
    wire [31:0] PCPlus4_F;     // Sequential address for the following instruction.
    wire        PCSrc_M;       // High when the memory stage redirects the fetch PC.
    wire [31:0] BranchTarget_M;// Redirect address for branches, jumps, or JALR.
    wire        Stall_F;       // Freezes fetch and IF/ID state for an outstanding hazard.
    wire        Stall_M = 1'b0;// Reserved memory-stage stall; currently not used.
    wire        HaltStarting;  // High for the first cycle that identifies a stop condition.
    wire        Flush_Pipe;    // High when a taken control transfer must discard younger work.
    wire        AccessFault_M; // High when the memory stage detects an invalid access.
    wire        Cancel_Younger = Flush_Pipe || AccessFault_M; // Stops division before younger instructions commit.

    fetch #(
        .MEM_DEPTH(IMEM_DEPTH), // Size of the instruction-memory array.
        .MEM_FILE(MEM_FILE)     // Program image copied into instruction memory.
    ) u_fetch (
        .clk_F(clk),                    // Shared pipeline clock.
        .rst_F(rst),                    // Resets the program counter.
        .stall_F(Stall_F),              // Holds the program counter when needed.
        .PCSrc_F(PCSrc_M),              // Applies a branch or jump redirect.
        .BranchTarget_F(BranchTarget_M),// Supplies the redirect address.
        .PC_F(PC_F),                    // Current instruction address.
        .Instr_F(Instr_F),              // Fetched instruction word.
        .PCPlus4_F(PCPlus4_F)           // Sequential next instruction address.
    );

    // Fetch-to-decode pipeline state
    reg [31:0] Instr_D_reg; // Instruction held in the decode stage.
    reg [31:0] PC_D_reg;    // Address associated with Instr_D_reg.

    always @(posedge clk or posedge rst) begin
        if (rst) begin // Reset both values to restart fetch at address zero.
            Instr_D_reg <= 32'h00000013;
            PC_D_reg    <= 32'd0;
        end else if (Flush_Pipe) begin // Replace younger instructions with NOPs after a redirect.
            Instr_D_reg <= 32'h00000013;
            PC_D_reg    <= 32'd0;
        end else if (HaltStarting) begin // Stop younger instruction flow before a fault or halt commits.
            Instr_D_reg <= 32'h00000013;
            PC_D_reg    <= 32'd0;
        end else if (Stall_F) begin // Hold the fetched instruction and PC during a stall.
            Instr_D_reg <= Instr_D_reg;
            PC_D_reg    <= PC_D_reg;
        end else begin // Advance one instruction from fetch into decode.
            Instr_D_reg <= Instr_F;
            PC_D_reg    <= PC_F;
        end
    end

    // Instruction decode
    wire [31:0] RS1Data_D, RS2Data_D; // Operand values read from the register file.
    wire [31:0] Imm_D;                // Sign-extended immediate for the decoded instruction.
    wire [4:0]  RS1_D, RS2_D, RD_D;  // Source and destination register indices.
    wire        RegWrite_D;           // Requests a write to RD_D on completion.
    wire        ALUSrc_D;             // Selects Imm_D instead of RS2Data_D for the ALU.
    wire        MemRead_D;            // Requests a data-memory read.
    wire        MemWrite_D;           // Requests a data-memory write.
    wire        MemToReg_D;           // Selects memory data instead of ALU data for writeback.
    wire        Branch_D;             // Marks a conditional branch instruction.
    wire        Jump_D;               // Marks JAL control flow.
    wire        Jalr_D;               // Marks JALR control flow.
    wire        UsePC_D;              // Makes PC_D participate in the AUIPC calculation.
    wire        UseZero_D;            // Makes zero participate in the LUI calculation.
    wire [2:0]  BranchFunct3_D;       // Selects the branch comparison type.
    wire [2:0]  MemFunct3_D;          // Selects byte, halfword, or word memory behavior.
    wire [4:0]  ALUCtrl_D;            // Selects the decoded arithmetic or logic operation.
    wire        Illegal_D;            // High for an unsupported instruction encoding.
    wire        Halt_D;               // High for ECALL or EBREAK.
    reg         halted_reg;           // Latched status exposed by the halted output.

    // Writeback arrives here from the final pipeline stage.
    wire        RegWrite_W;  // Writeback-stage permission to update the register file.
    wire [4:0]  RD_W;        // Destination register selected by writeback.
    wire [31:0] WriteData_W; // Final value sent to the register file.

    decode #(
        .WRITE_BYPASS(1) // Read newly written register values directly in the decode stage.
    ) u_decode (
        .clk_D(clk),                   // Shared decode-stage clock.
        .rst_D(rst),                   // Clears register-file and decode state.
        .Instr_D(Instr_D_reg),         // Instruction waiting for decode.
        .RegWrite_W(RegWrite_W),       // Writeback write-enable.
        .RD_W(RD_W),                   // Writeback destination register.
        .WriteData_W(WriteData_W),     // Writeback value.
        .RS1Data_D(RS1Data_D),         // Decoded first operand value.
        .RS2Data_D(RS2Data_D),         // Decoded second operand value.
        .Imm_D(Imm_D),                 // Decoded and sign-extended immediate.
        .RS1_D(RS1_D),                 // First source-register index.
        .RS2_D(RS2_D),                 // Second source-register index.
        .RD_D(RD_D),                   // Destination-register index.
        .RegWrite_D(RegWrite_D),       // Register-write request.
        .ALUSrc_D(ALUSrc_D),           // Immediate-versus-register ALU source.
        .MemRead_D(MemRead_D),         // Memory-read request.
        .MemWrite_D(MemWrite_D),       // Memory-write request.
        .MemToReg_D(MemToReg_D),       // Memory-versus-ALU writeback source.
        .Branch_D(Branch_D),           // Conditional-branch indication.
        .BranchFunct3_D(BranchFunct3_D), // Branch comparison type.
        .MemFunct3_D(MemFunct3_D),     // Memory access type.
        .Illegal_D(Illegal_D),          // Unsupported encoding indication.
        .Halt_D(Halt_D),                // Stop-instruction indication.
        .Jump_D(Jump_D),                // JAL indication.
        .Jalr_D(Jalr_D),                // JALR indication.
        .UsePC_D(UsePC_D),              // AUIPC operand source.
        .UseZero_D(UseZero_D),          // LUI operand source.
        .ALUCtrl_D(ALUCtrl_D)           // Selected ALU operation.
    );

    // A load-use hazard needs one cycle of delay before execution can continue.
    wire LoadUseStall = MemRead_E_reg && RD_E_reg != 5'd0 && // Wait when a load result is needed too soon.
                        (RD_E_reg == RS1_D || RD_E_reg == RS2_D);
    wire IsDiv_E = ALUCtrl_E_reg == 5'd14 || ALUCtrl_E_reg == 5'd15 || // Identify divide/remainder operations.
                   ALUCtrl_E_reg == 5'd16 || ALUCtrl_E_reg == 5'd17;
    wire DivBusy;            // High while the iterative divider is operating.
    wire DivDone;            // High when a divider result is ready.
    wire [31:0] DivResult;   // Quotient or remainder returned by the divider.
    reg DivIssued_E;         // Prevents issuing the same division more than once.
    wire DivStart = IsDiv_E && !DivIssued_E; // Starts the divider once for the current instruction.
    wire DivAcknowledge = IsDiv_E && DivDone && !Stall_M && !Flush_Pipe; // Clears completed division state.
    wire Stall_Div = IsDiv_E && !DivDone; // Holds pipeline progress until division finishes.
    assign Stall_F = LoadUseStall || Stall_M || Stall_Div ||
                     HaltStarting || halted_reg;
    assign halted = halted_reg;

    always @(posedge clk or posedge rst) begin
        if (rst)
            halted_reg <= 1'b0;
        else if (HaltStarting)
            halted_reg <= 1'b1;
    end

    always @(posedge clk or posedge rst) begin
        if (rst)
            DivIssued_E <= 1'b0;
        else if (Flush_Pipe || AccessFault_M || !IsDiv_E)
            DivIssued_E <= 1'b0;
        else if (DivStart)
            DivIssued_E <= 1'b1;
        else if (DivAcknowledge)
            DivIssued_E <= 1'b0;
    end

    // Decode-to-execute pipeline state
    reg [31:0] RS1Data_E_reg; // Operand-one value saved for execute.
    reg [31:0] RS2Data_E_reg; // Operand-two or store-data value saved for execute.
    reg [31:0] Imm_E_reg;     // Immediate saved for execute and JALR address calculation.
    reg [31:0] PC_E_reg;      // Instruction address saved for PC-relative calculations.
    reg [4:0]  RD_E_reg;      // Destination register carried into later stages.
    reg [4:0]  RS1_E_reg;     // Source register-one index used for forwarding.
    reg [4:0]  RS2_E_reg;     // Source register-two index used for forwarding.
    reg        RegWrite_E_reg;// Enables writeback for this execute-stage instruction.
    reg        ALUSrc_E_reg;  // Selects the immediate rather than RS2 in execute.
    reg        MemRead_E_reg; // Requests a memory read in the memory stage.
    reg        MemWrite_E_reg;// Requests a memory write in the memory stage.
    reg        MemToReg_E_reg;// Selects memory data for writeback.
    reg        Branch_E_reg;  // Marks a conditional branch.
    reg        Jump_E_reg;    // Marks JAL.
    reg        Jalr_E_reg;    // Marks JALR.
    reg        UsePC_E_reg;   // Uses PC_E_reg as one ALU operand.
    reg        UseZero_E_reg; // Uses zero as one ALU operand for LUI.
    reg        Illegal_E_reg; // Propagates an illegal-instruction stop.
    reg        Halt_E_reg;    // Propagates ECALL or EBREAK.
    reg [2:0]  BranchFunct3_E_reg; // Branch comparison operation.
    reg [2:0]  MemFunct3_E_reg;    // Byte, halfword, or word access operation.
    reg [4:0]  ALUCtrl_E_reg;      // Execute operation selected for this instruction.

    always @(posedge clk or posedge rst) begin
        if (rst) begin
            {RegWrite_E_reg, ALUSrc_E_reg, MemRead_E_reg, MemWrite_E_reg,
             MemToReg_E_reg, Branch_E_reg, Jump_E_reg, Jalr_E_reg,
             UsePC_E_reg, UseZero_E_reg} <= 10'b0;
            RS1Data_E_reg <= 32'd0;
            RS2Data_E_reg <= 32'd0;
            Imm_E_reg <= 32'd0;
            PC_E_reg <= 32'd0;
            Illegal_E_reg <= 1'b0;
            Halt_E_reg <= 1'b0;
            RD_E_reg <= 5'd0;
            RS1_E_reg <= 5'd0;
            RS2_E_reg <= 5'd0;
            BranchFunct3_E_reg <= 3'b0;
            MemFunct3_E_reg <= 3'b0;
            ALUCtrl_E_reg <= 5'b0;
            Illegal_E_reg <= 1'b0;
            Halt_E_reg <= 1'b0;
        end else if (Flush_Pipe) begin
            RS1Data_E_reg  <= 32'd0;
            RS2Data_E_reg  <= 32'd0;
            Imm_E_reg      <= 32'd0;
            PC_E_reg       <= 32'd0;
            RD_E_reg       <= 5'd0;
            RS1_E_reg      <= 5'd0;
            RS2_E_reg      <= 5'd0;
            {RegWrite_E_reg, ALUSrc_E_reg, MemRead_E_reg, MemWrite_E_reg,
             MemToReg_E_reg, Branch_E_reg, Jump_E_reg, Jalr_E_reg,
             UsePC_E_reg, UseZero_E_reg} <= 10'b0;
            BranchFunct3_E_reg <= 3'b0;
            MemFunct3_E_reg <= 3'b0;
            ALUCtrl_E_reg <= 5'b0;
            Illegal_E_reg <= 1'b0;
            Halt_E_reg <= 1'b0;
        end else if (HaltStarting) begin
            RS1Data_E_reg <= 32'd0;
            RS2Data_E_reg <= 32'd0;
            Imm_E_reg <= 32'd0;
            RD_E_reg <= 5'd0;
            RS1_E_reg <= 5'd0;
            RS2_E_reg <= 5'd0;
            {RegWrite_E_reg, ALUSrc_E_reg, MemRead_E_reg, MemWrite_E_reg,
             MemToReg_E_reg, Branch_E_reg, Jump_E_reg, Jalr_E_reg,
             UsePC_E_reg, UseZero_E_reg} <= 10'b0;
            BranchFunct3_E_reg <= 3'b0;
            MemFunct3_E_reg <= 3'b0;
            ALUCtrl_E_reg <= 5'b0;
            Illegal_E_reg <= 1'b0;
            Halt_E_reg <= 1'b0;
        end else if (Stall_M || Stall_Div) begin
        end else if (LoadUseStall) begin
            RS1Data_E_reg  <= 32'd0;
            RS2Data_E_reg  <= 32'd0;
            Imm_E_reg      <= 32'd0;
            PC_E_reg       <= PC_E_reg;
            RD_E_reg       <= 5'd0;
            RS1_E_reg      <= 5'd0;
            RS2_E_reg      <= 5'd0;
            {RegWrite_E_reg, ALUSrc_E_reg, MemRead_E_reg, MemWrite_E_reg,
             MemToReg_E_reg, Branch_E_reg, Jump_E_reg, Jalr_E_reg,
             UsePC_E_reg, UseZero_E_reg} <= 10'b0;
            Illegal_E_reg <= 1'b0;
            Halt_E_reg <= 1'b0;
            BranchFunct3_E_reg <= 3'b0;
            MemFunct3_E_reg <= 3'b0;
            ALUCtrl_E_reg <= 5'b0;
        end else begin
            RS1Data_E_reg  <= RS1Data_D;
            RS2Data_E_reg  <= RS2Data_D;
            Imm_E_reg      <= Imm_D;
            PC_E_reg       <= PC_D_reg;
            RD_E_reg       <= RD_D;
            RS1_E_reg      <= RS1_D;
            RS2_E_reg      <= RS2_D;
            RegWrite_E_reg <= RegWrite_D;
            ALUSrc_E_reg   <= ALUSrc_D;
            MemRead_E_reg  <= MemRead_D;
            MemWrite_E_reg <= MemWrite_D;
            MemToReg_E_reg <= MemToReg_D;
            Branch_E_reg   <= Branch_D;
            Jump_E_reg     <= Jump_D;
            Jalr_E_reg     <= Jalr_D;
            UsePC_E_reg    <= UsePC_D;
            UseZero_E_reg  <= UseZero_D;
            Illegal_E_reg  <= Illegal_D;
            Halt_E_reg     <= Halt_D;
            BranchFunct3_E_reg <= BranchFunct3_D;
            MemFunct3_E_reg <= MemFunct3_D;
            ALUCtrl_E_reg  <= ALUCtrl_D;
        end
    end

    // Execute
    wire [31:0] ALUResult_E;       // Final execute result, including divider output.
    wire [31:0] ALUResult_Base_E;  // Result produced by the combinational execute unit.
    wire [31:0] BranchTarget_E;    // Destination address for a branch or jump.
    wire        Zero_E;            // High when the execute result is zero.
    wire        BranchTaken_E;     // High when the decoded branch condition succeeds.
    wire        TargetMisaligned_E;// High when control flow targets a non-word-aligned address.
    wire [31:0] ForwardRS1_E;      // Operand-one value after forwarding.
    wire [31:0] ForwardRS2_E;      // Operand-two value after forwarding.

    // Prefer the newest result, then fall back to writeback or the value in decode.
    assign ForwardRS1_E =
        (RegWrite_M_reg && RD_M_reg != 5'd0 &&
         !MemRead_M_reg && RD_M_reg == RS1_E_reg) ? ALUResult_M_reg :
        (RegWrite_W && RD_W != 5'd0 && RD_W == RS1_E_reg) ? WriteData_W :
        RS1Data_E_reg;

    assign ForwardRS2_E =
        (RegWrite_M_reg && RD_M_reg != 5'd0 &&
         !MemRead_M_reg && RD_M_reg == RS2_E_reg) ? ALUResult_M_reg :
        (RegWrite_W && RD_W != 5'd0 && RD_W == RS2_E_reg) ? WriteData_W :
        RS2Data_E_reg;

    rv32m_divider u_divider (
        .clk(clk),                                      // Iterative divider clock.
        .rst(rst),                                      // Clears divider state on reset.
        .cancel(Cancel_Younger),                        // Aborts division after a flush or fault.
        .start(DivStart),                               // Begins a new division operation.
        .acknowledge(DivAcknowledge),                   // Consumes a completed result.
        .signed_mode(ALUCtrl_E_reg == 5'd14 || ALUCtrl_E_reg == 5'd16), // DIV/REM use signed math.
        .remainder_mode(ALUCtrl_E_reg == 5'd16 || ALUCtrl_E_reg == 5'd17), // Select remainder output.
        .dividend(ForwardRS1_E),                        // Forwarded dividend operand.
        .divisor(ForwardRS2_E),                         // Forwarded divisor operand.
        .busy(DivBusy),                                 // Reports that work is still in progress.
        .done(DivDone),                                 // Reports that a result is ready.
        .result(DivResult)                              // Supplies quotient or remainder.
    );

    assign ALUResult_E = IsDiv_E ? DivResult : ALUResult_Base_E;

    execute #(
        .COMBINATIONAL_DIV(0)
    ) u_execute (
        .RS1Data_E(ForwardRS1_E),       // Forwarded first operand.
        .RS2Data_E(ForwardRS2_E),       // Forwarded second operand.
        .Imm_E(Imm_E_reg),              // Decoded immediate operand.
        .ALUSrc_E(ALUSrc_E_reg),        // Chooses immediate or register-two.
        .ALUCtrl_E(ALUCtrl_E_reg),      // Chooses arithmetic or branch operation.
        .PC_E(PC_E_reg),                // Current instruction address.
        .BranchFunct3_E(BranchFunct3_E_reg), // Selects branch comparison.
        .Branch_E(Branch_E_reg),        // Enables conditional branch logic.
        .Jump_E(Jump_E_reg),            // Marks JAL for link-value handling.
        .Jalr_E(Jalr_E_reg),            // Marks JALR for register-based target.
        .UsePC_E(UsePC_E_reg),          // Uses PC instead of RS1 for AUIPC.
        .UseZero_E(UseZero_E_reg),      // Uses zero instead of RS1 for LUI.
        .DivResult_E(DivResult),        // Iterative division result.
        .ALUResult_E(ALUResult_Base_E), // Combinational ALU output.
        .Zero_E(Zero_E),                // Result-is-zero flag.
        .BranchTaken_E(BranchTaken_E),  // Successful branch decision.
        .TargetMisaligned_E(TargetMisaligned_E), // Misaligned control target flag.
        .BranchTarget_E(BranchTarget_E) // Calculated redirect target.
    );

    assign HaltStarting = !Flush_Pipe &&
                          (AccessFault_M ||
                           (!Stall_M &&
                            (Illegal_E_reg || Halt_E_reg || TargetMisaligned_E)));

    // Execute-to-memory pipeline state
    reg [31:0] ALUResult_M_reg;    // Address or arithmetic result entering memory.
    reg [31:0] WriteData_M_reg;    // Register value to store for SW, SH, or SB.
    reg [31:0] BranchTarget_M_reg; // Redirect address captured for this control transfer.
    reg [2:0] MemFunct3_M_reg;     // Memory access width and signedness.
    reg [4:0]  RD_M_reg;           // Destination register carried to writeback.
    reg        RegWrite_M_reg;     // Enables register writeback.
    reg        MemRead_M_reg;      // Enables a memory read.
    reg        MemWrite_M_reg;     // Enables a memory write.
    reg        MemToReg_M_reg;     // Selects loaded memory data in writeback.
    reg        PCSrc_M_reg;        // Latches a taken branch or jump redirect.

    always @(posedge clk or posedge rst) begin
        if (rst) begin
            {RegWrite_M_reg, MemRead_M_reg, MemWrite_M_reg, MemToReg_M_reg, PCSrc_M_reg} <= 5'b0;
            RD_M_reg <= 5'd0;
            ALUResult_M_reg <= 32'd0;
            WriteData_M_reg <= 32'd0;
            BranchTarget_M_reg <= 32'd0;
            MemFunct3_M_reg <= 3'b0;
        end else if (Flush_Pipe) begin
            ALUResult_M_reg    <= 32'd0;
            WriteData_M_reg    <= 32'd0;
            BranchTarget_M_reg <= 32'd0;
            MemFunct3_M_reg    <= 3'b0;
            RD_M_reg           <= 5'd0;
            {RegWrite_M_reg, MemRead_M_reg, MemWrite_M_reg, MemToReg_M_reg, PCSrc_M_reg} <= 5'b0;
        end else if (AccessFault_M) begin
            ALUResult_M_reg    <= 32'd0;
            WriteData_M_reg    <= 32'd0;
            BranchTarget_M_reg <= 32'd0;
            MemFunct3_M_reg    <= 3'b0;
            RD_M_reg           <= 5'd0;
            {RegWrite_M_reg, MemRead_M_reg, MemWrite_M_reg, MemToReg_M_reg, PCSrc_M_reg} <= 5'b0;
        end else if (TargetMisaligned_E && !Stall_M) begin
            ALUResult_M_reg    <= 32'd0;
            WriteData_M_reg    <= 32'd0;
            BranchTarget_M_reg <= 32'd0;
            MemFunct3_M_reg    <= 3'b0;
            RD_M_reg           <= 5'd0;
            {RegWrite_M_reg, MemRead_M_reg, MemWrite_M_reg, MemToReg_M_reg, PCSrc_M_reg} <= 5'b0;
        end else if (Stall_M) begin
        end else if (Stall_Div) begin
            ALUResult_M_reg    <= 32'd0;
            WriteData_M_reg    <= 32'd0;
            BranchTarget_M_reg <= 32'd0;
            MemFunct3_M_reg    <= 3'b0;
            RD_M_reg           <= 5'd0;
            {RegWrite_M_reg, MemRead_M_reg, MemWrite_M_reg, MemToReg_M_reg, PCSrc_M_reg} <= 5'b0;
        end else begin
            ALUResult_M_reg    <= ALUResult_E;
            WriteData_M_reg    <= ForwardRS2_E;
            BranchTarget_M_reg <= BranchTarget_E;
            MemFunct3_M_reg    <= MemFunct3_E_reg;
            RD_M_reg           <= RD_E_reg;
            RegWrite_M_reg     <= RegWrite_E_reg;
            MemRead_M_reg      <= MemRead_E_reg;
            MemWrite_M_reg     <= MemWrite_E_reg;
            MemToReg_M_reg     <= MemToReg_E_reg;
            PCSrc_M_reg        <= !TargetMisaligned_E &&
                                  (Jump_E_reg | Jalr_E_reg | BranchTaken_E);
        end
    end

    assign PCSrc_M        = PCSrc_M_reg;
    assign BranchTarget_M = BranchTarget_M_reg;
    assign Flush_Pipe     = PCSrc_M_reg;

    // Memory
    wire [31:0] ReadData_M; // Value read by the memory stage or MMIO switch register.

    memory_stage #(
        .MEM_DEPTH(DMEM_DEPTH),
        .MEM_FILE(DMEM_FILE)
    ) u_memory (
        .clk_M(clk),                    // Memory-stage clock.
        .rst_M(rst),                    // Clears memory-mapped LEDs on reset.
        .MemRead_M(MemRead_M_reg),      // Enables the current read.
        .MemWrite_M(MemWrite_M_reg),    // Enables the current write.
        .ALUResult_M(ALUResult_M_reg),  // Memory address or MMIO address.
        .WriteData_M(WriteData_M_reg),  // Data to write to memory or LEDs.
        .MemFunct3_M(MemFunct3_M_reg), // Access width and signedness.
        .Switches_M(switches),          // Physical switch input.
        .ReadData_M(ReadData_M),        // Memory or MMIO read result.
        .LEDs_M(leds),                  // Physical LED output.
        .AccessFault_M(AccessFault_M)   // Reports invalid or misaligned access.
    );

    // Memory-to-writeback pipeline state
    reg [31:0] ALUResult_W_reg; // ALU result held until writeback.
    reg [31:0] ReadData_W_reg;  // Memory result held until writeback.
    reg [4:0]  RD_W_reg;        // Destination register held until writeback.
    reg        RegWrite_W_reg;  // Latches whether writeback should update a register.
    reg        MemToReg_W_reg;  // Latches the source choice for WriteData_W.
    reg        Fault_W_reg;     // Suppresses writeback after a memory fault.

    always @(posedge clk or posedge rst) begin
        if (rst) begin
            RegWrite_W_reg <= 1'b0;
            RD_W_reg       <= 5'd0;
            Fault_W_reg    <= 1'b0;
            ALUResult_W_reg <= 32'd0;
            ReadData_W_reg  <= 32'd0;
            MemToReg_W_reg  <= 1'b0;
        end else begin
            ALUResult_W_reg <= ALUResult_M_reg;
            ReadData_W_reg  <= ReadData_M;
            RD_W_reg        <= RD_M_reg;
            RegWrite_W_reg  <= RegWrite_M_reg;
            MemToReg_W_reg  <= MemToReg_M_reg;
            Fault_W_reg     <= AccessFault_M;
        end
    end

    // Writeback
    writeback u_writeback (
        .MemToReg_W(MemToReg_W_reg),         // Chooses memory or ALU data.
        .ALUResult_W(ALUResult_W_reg),       // ALU-result candidate.
        .ReadData_W(ReadData_W_reg),         // Memory-result candidate.
        .RegWrite_W_in(RegWrite_W_reg && !Fault_W_reg), // Registers only if no fault occurred.
        .RD_W_in(RD_W_reg),                  // Candidate destination register.
        .WriteData_W(WriteData_W),           // Final value written to decode.
        .RegWrite_W(RegWrite_W),             // Final write-enable signal.
        .RD_W(RD_W)                          // Final destination register index.
    );

endmodule
