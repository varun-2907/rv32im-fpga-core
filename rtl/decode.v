`timescale 1ns/1ps
// Decode instructions and provide register operands to the rest of the processor.
module decode #(
    parameter REGS = 32,        // Number of registers in the register file.
    parameter WRITE_BYPASS = 0  // Enables same-cycle decode readback of newly written values.
)(
    input  wire        clk_D,       // Decode/register-write clock.
    input  wire        rst_D,       // Clears the register file.
    input  wire [31:0] Instr_D,     // Instruction word to decode.
    input  wire        RegWrite_W,  // Writeback enable.
    input  wire [4:0]  RD_W,        // Writeback destination.
    input  wire [31:0] WriteData_W, // Writeback value.
    output wire [31:0] RS1Data_D,   // Value of source register 1.
    output wire [31:0] RS2Data_D,   // Value of source register 2.
    output wire [31:0] Imm_D,       // Instruction-format immediate.
    output wire [4:0]  RS1_D,       // Source register 1 index.
    output wire [4:0]  RS2_D,       // Source register 2 index.
    output wire [4:0]  RD_D,        // Destination register index.
    output reg         RegWrite_D, // Request a destination-register write.
    output reg         ALUSrc_D,   // Choose immediate instead of RS2.
    output reg         MemRead_D,  // Request a load.
    output reg         MemWrite_D, // Request a store.
    output reg         MemToReg_D, // Choose memory data for writeback.
    output reg         Branch_D,   // Mark a conditional branch.
    output reg  [4:0]  ALUCtrl_D,  // Select the ALU operation.
    output reg         Illegal_D,  // Mark an unsupported encoding.
    output reg         Halt_D,     // Mark ECALL or EBREAK.
    output wire [2:0]  MemFunct3_D, // Select load/store width and signedness.
    output reg  [2:0]  BranchFunct3_D,// Select branch comparison.
    output reg         Jump_D,     // Mark JAL.
    output reg         Jalr_D,     // Mark JALR.
    output reg         UsePC_D,    // Mark AUIPC.
    output reg         UseZero_D   // Mark LUI.
);

    localparam [4:0] ALU_ADD    = 5'd0;
    localparam [4:0] ALU_SUB    = 5'd1;
    localparam [4:0] ALU_MUL    = 5'd2;
    localparam [4:0] ALU_AND    = 5'd3;
    localparam [4:0] ALU_OR     = 5'd4;
    localparam [4:0] ALU_XOR    = 5'd5;
    localparam [4:0] ALU_SLL    = 5'd6;
    localparam [4:0] ALU_SRL    = 5'd7;
    localparam [4:0] ALU_SRA    = 5'd8;
    localparam [4:0] ALU_SLT    = 5'd9;
    localparam [4:0] ALU_SLTU   = 5'd10;
    localparam [4:0] ALU_MULH   = 5'd11;
    localparam [4:0] ALU_MULHSU = 5'd12;
    localparam [4:0] ALU_MULHU  = 5'd13;
    localparam [4:0] ALU_DIV    = 5'd14;
    localparam [4:0] ALU_DIVU   = 5'd15;
    localparam [4:0] ALU_REM    = 5'd16;
    localparam [4:0] ALU_REMU   = 5'd17;

    localparam [6:0] OP_LOAD   = 7'b0000011;
    localparam [6:0] OP_MISC   = 7'b0001111;
    localparam [6:0] OP_IMM    = 7'b0010011;
    localparam [6:0] OP_AUIPC  = 7'b0010111;
    localparam [6:0] OP_STORE  = 7'b0100011;
    localparam [6:0] OP_REG    = 7'b0110011;
    localparam [6:0] OP_LUI    = 7'b0110111;
    localparam [6:0] OP_BRANCH = 7'b1100011;
    localparam [6:0] OP_JALR   = 7'b1100111;
    localparam [6:0] OP_JAL    = 7'b1101111;

    reg [31:0] regfile [0:REGS-1]; // 32 architectural general-purpose registers.
    integer k; // Loop index used to initialize or reset registers.
    initial begin
        for (k = 0; k < REGS; k = k + 1)
            regfile[k] = 32'd0;
    end

    wire [6:0] opcode = Instr_D[6:0]; // Identifies the instruction format and family.
    wire [2:0] funct3 = Instr_D[14:12]; // Selects a subtype within the opcode.
    wire [6:0] funct7 = Instr_D[31:25]; // Supplies R-type and shift variant encoding.

    assign RS1_D = Instr_D[19:15];
    assign RS2_D = Instr_D[24:20];
    assign RD_D  = Instr_D[11:7];
    assign MemFunct3_D = funct3;

    assign RS1Data_D = (RS1_D == 5'd0) ? 32'd0 :
                       (WRITE_BYPASS && RegWrite_W && RD_W == RS1_D) ? WriteData_W :
                       regfile[RS1_D];
    assign RS2Data_D = (RS2_D == 5'd0) ? 32'd0 :
                       (WRITE_BYPASS && RegWrite_W && RD_W == RS2_D) ? WriteData_W :
                       regfile[RS2_D];

    wire [31:0] imm_i = {{20{Instr_D[31]}}, Instr_D[31:20]}; // Sign-extended I immediate.
    wire [31:0] imm_s = {{20{Instr_D[31]}}, Instr_D[31:25], Instr_D[11:7]}; // Sign-extended S immediate.
    wire [31:0] imm_b = {{19{Instr_D[31]}}, Instr_D[31], Instr_D[7], // Sign-extended branch immediate.
                         Instr_D[30:25], Instr_D[11:8], 1'b0};
    wire [31:0] imm_u = {Instr_D[31:12], 12'b0}; // Upper 20 immediate shifted into bits 31:12.
    wire [31:0] imm_j = {{11{Instr_D[31]}}, Instr_D[31], Instr_D[19:12], // Sign-extended jump immediate.
                         Instr_D[20], Instr_D[30:21], 1'b0};
    reg valid_encoding; // High only when the opcode/funct fields form a supported instruction.

    assign Imm_D = (opcode == OP_STORE) ? imm_s :
                   (opcode == OP_BRANCH) ? imm_b :
                   (opcode == OP_LUI || opcode == OP_AUIPC) ? imm_u :
                   (opcode == OP_JAL) ? imm_j : imm_i;

    always @* begin
        RegWrite_D = 1'b0;
        ALUSrc_D = 1'b0;
        MemRead_D = 1'b0;
        MemWrite_D = 1'b0;
        MemToReg_D = 1'b0;
        Branch_D = 1'b0;
        Jump_D = 1'b0;
        Jalr_D = 1'b0;
        UsePC_D = 1'b0;
        UseZero_D = 1'b0;
        Illegal_D = 1'b1;
        Halt_D = 1'b0;
        valid_encoding = 1'b0;
        BranchFunct3_D = funct3;
        ALUCtrl_D = ALU_ADD;

        case (opcode)
            OP_REG: begin
                case (funct3)
                    3'b000: begin
                        if (funct7 == 7'b0000000) begin
                            valid_encoding = 1'b1;
                            ALUCtrl_D = ALU_ADD;
                        end else if (funct7 == 7'b0100000) begin
                            valid_encoding = 1'b1;
                            ALUCtrl_D = ALU_SUB;
                        end else if (funct7 == 7'b0000001) begin
                            valid_encoding = 1'b1;
                            ALUCtrl_D = ALU_MUL;
                        end
                    end
                    3'b001: begin
                        if (funct7 == 7'b0000000) begin
                            valid_encoding = 1'b1;
                            ALUCtrl_D = ALU_SLL;
                        end else if (funct7 == 7'b0000001) begin
                            valid_encoding = 1'b1;
                            ALUCtrl_D = ALU_MULH;
                        end
                    end
                    3'b010: begin
                        if (funct7 == 7'b0000000) begin
                            valid_encoding = 1'b1;
                            ALUCtrl_D = ALU_SLT;
                        end else if (funct7 == 7'b0000001) begin
                            valid_encoding = 1'b1;
                            ALUCtrl_D = ALU_MULHSU;
                        end
                    end
                    3'b011: begin
                        if (funct7 == 7'b0000000) begin
                            valid_encoding = 1'b1;
                            ALUCtrl_D = ALU_SLTU;
                        end else if (funct7 == 7'b0000001) begin
                            valid_encoding = 1'b1;
                            ALUCtrl_D = ALU_MULHU;
                        end
                    end
                    3'b100: begin
                        if (funct7 == 7'b0000000) begin
                            valid_encoding = 1'b1;
                            ALUCtrl_D = ALU_XOR;
                        end else if (funct7 == 7'b0000001) begin
                            valid_encoding = 1'b1;
                            ALUCtrl_D = ALU_DIV;
                        end
                    end
                    3'b101: begin
                        if (funct7 == 7'b0000000) begin
                            valid_encoding = 1'b1;
                            ALUCtrl_D = ALU_SRL;
                        end else if (funct7 == 7'b0100000) begin
                            valid_encoding = 1'b1;
                            ALUCtrl_D = ALU_SRA;
                        end else if (funct7 == 7'b0000001) begin
                            valid_encoding = 1'b1;
                            ALUCtrl_D = ALU_DIVU;
                        end
                    end
                    3'b110: begin
                        if (funct7 == 7'b0000000) begin
                            valid_encoding = 1'b1;
                            ALUCtrl_D = ALU_OR;
                        end else if (funct7 == 7'b0000001) begin
                            valid_encoding = 1'b1;
                            ALUCtrl_D = ALU_REM;
                        end
                    end
                    3'b111: begin
                        if (funct7 == 7'b0000000) begin
                            valid_encoding = 1'b1;
                            ALUCtrl_D = ALU_AND;
                        end else if (funct7 == 7'b0000001) begin
                            valid_encoding = 1'b1;
                            ALUCtrl_D = ALU_REMU;
                        end
                    end
                endcase
                if (valid_encoding) begin
                    RegWrite_D = 1'b1;
                    Illegal_D = 1'b0;
                end
            end
            OP_IMM: begin
                case (funct3)
                    3'b000: begin ALUCtrl_D = ALU_ADD; valid_encoding = 1'b1; end
                    3'b010: begin ALUCtrl_D = ALU_SLT; valid_encoding = 1'b1; end
                    3'b011: begin ALUCtrl_D = ALU_SLTU; valid_encoding = 1'b1; end
                    3'b100: begin ALUCtrl_D = ALU_XOR; valid_encoding = 1'b1; end
                    3'b110: begin ALUCtrl_D = ALU_OR; valid_encoding = 1'b1; end
                    3'b111: begin ALUCtrl_D = ALU_AND; valid_encoding = 1'b1; end
                    3'b001: begin
                        ALUCtrl_D = ALU_SLL;
                        valid_encoding = (Instr_D[31:25] == 7'b0000000);
                    end
                    3'b101: begin
                        ALUCtrl_D = Instr_D[30] ? ALU_SRA : ALU_SRL;
                        valid_encoding = (Instr_D[31:25] == 7'b0000000 ||
                                          Instr_D[31:25] == 7'b0100000);
                    end
                endcase
                if (valid_encoding) begin
                    RegWrite_D = 1'b1;
                    ALUSrc_D = 1'b1;
                    Illegal_D = 1'b0;
                end
            end
            OP_LOAD: begin
                if (funct3 == 3'b000 || funct3 == 3'b001 || funct3 == 3'b010 ||
                    funct3 == 3'b100 || funct3 == 3'b101) begin
                    valid_encoding = 1'b1;
                    RegWrite_D = 1'b1;
                    ALUSrc_D = 1'b1;
                    MemRead_D = 1'b1;
                    MemToReg_D = 1'b1;
                    Illegal_D = 1'b0;
                end
            end
            OP_STORE: begin
                if (funct3 == 3'b000 || funct3 == 3'b001 || funct3 == 3'b010) begin
                    valid_encoding = 1'b1;
                    ALUSrc_D = 1'b1;
                    MemWrite_D = 1'b1;
                    Illegal_D = 1'b0;
                end
            end
            OP_BRANCH: begin
                if (funct3 == 3'b000 || funct3 == 3'b001 || funct3 == 3'b100 ||
                    funct3 == 3'b101 || funct3 == 3'b110 || funct3 == 3'b111) begin
                    Branch_D = 1'b1;
                    ALUCtrl_D = ALU_SUB;
                    Illegal_D = 1'b0;
                end
            end
            OP_LUI: begin
                RegWrite_D = 1'b1;
                ALUSrc_D = 1'b1;
                UseZero_D = 1'b1;
                Illegal_D = 1'b0;
            end
            OP_AUIPC: begin
                RegWrite_D = 1'b1;
                ALUSrc_D = 1'b1;
                UsePC_D = 1'b1;
                Illegal_D = 1'b0;
            end
            OP_JAL: begin
                RegWrite_D = 1'b1;
                Jump_D = 1'b1;
                Illegal_D = 1'b0;
            end
            OP_JALR: begin
                if (funct3 == 3'b000) begin
                    RegWrite_D = 1'b1;
                    Jalr_D = 1'b1;
                    Illegal_D = 1'b0;
                end
            end
            OP_MISC: begin
                // This core supports only the base FENCE encoding, as a no-op.
                // FENCE.I and reserved encodings are illegal.
                if (funct3 == 3'b000 && Instr_D[31:28] == 4'b0000 &&
                    Instr_D[19:15] == 5'b00000 && Instr_D[11:7] == 5'b00000)
                    Illegal_D = 1'b0;
            end
            7'b1110011: begin
                if (Instr_D == 32'h00000073 || Instr_D == 32'h00100073) begin
                    Halt_D = 1'b1;
                    Illegal_D = 1'b0;
                end
            end
            default: begin
            end
        endcase
    end

    always @(posedge clk_D or posedge rst_D) begin
        if (rst_D) begin
            for (k = 0; k < REGS; k = k + 1)
                regfile[k] <= 32'd0;
        end else if (RegWrite_W && RD_W != 5'd0) begin
            regfile[RD_W] <= WriteData_W;
        end
    end

endmodule
