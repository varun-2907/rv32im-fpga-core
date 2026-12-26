`timescale 1ns/1ps
// Perform arithmetic, comparisons, and branch or jump target calculations.
module execute #(
    parameter COMBINATIONAL_DIV = 1 // Use Verilog division directly when enabled.
)(
    input  wire [31:0] RS1Data_E, // Forwarded first operand.
    input  wire [31:0] RS2Data_E, // Forwarded second operand.
    input  wire [31:0] Imm_E,     // Sign-extended immediate.
    input  wire        ALUSrc_E,  // Select immediate for operand B.
    input  wire [4:0]  ALUCtrl_E, // Select ALU operation.
    input  wire [31:0] PC_E,      // Address of the current instruction.
    input  wire [2:0]  BranchFunct3_E,// Select branch comparison.
    input  wire        Branch_E,  // Mark a conditional branch.
    input  wire        Jump_E,    // Mark JAL.
    input  wire        Jalr_E,    // Mark JALR.
    input  wire        UsePC_E,   // Use PC for AUIPC.
    input  wire        UseZero_E, // Use zero for LUI.
    input  wire [31:0] DivResult_E,// External iterative division result.
    output reg  [31:0] ALUResult_E,// Arithmetic, logic, or link result.
    output wire        Zero_E,     // Result equals zero.
    output wire        BranchTaken_E,// Branch comparison succeeded.
    output wire        TargetMisaligned_E,// Control target is not word aligned.
    output wire [31:0] BranchTarget_E// Branch or jump destination.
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

    wire [31:0] operand_a = UsePC_E ? PC_E : // First ALU operand after PC/zero selection.
                            UseZero_E ? 32'd0 : RS1Data_E;
    wire [31:0] operand_b = ALUSrc_E ? Imm_E : RS2Data_E; // Immediate or register-two operand.
    wire signed_product_a = (ALUCtrl_E == ALU_MULH || ALUCtrl_E == ALU_MULHSU) &&
                            RS1Data_E[31];
    wire signed_product_b = (ALUCtrl_E == ALU_MULH) && RS2Data_E[31];
    wire signed [32:0] mul_a = {signed_product_a, RS1Data_E};
    wire signed [32:0] mul_b = {signed_product_b, RS2Data_E};
    wire signed [65:0] mul_full = mul_a * mul_b;
    wire [31:0] division_result;

    generate
        if (COMBINATIONAL_DIV) begin : g_comb_div
            wire signed [31:0] signed_a = RS1Data_E;
            wire signed [31:0] signed_b = RS2Data_E;
            wire signed [31:0] signed_div = signed_a / signed_b;
            wire signed [31:0] signed_rem = signed_a % signed_b;
            assign division_result =
                (ALUCtrl_E == ALU_DIV) ?
                    (RS2Data_E == 32'd0 ? 32'hFFFF_FFFF :
                     (RS1Data_E == 32'h8000_0000 && RS2Data_E == 32'hFFFF_FFFF) ?
                         32'h8000_0000 : signed_div) :
                (ALUCtrl_E == ALU_DIVU) ?
                    (RS2Data_E == 32'd0 ? 32'hFFFF_FFFF : RS1Data_E / RS2Data_E) :
                (ALUCtrl_E == ALU_REM) ?
                    (RS2Data_E == 32'd0 ? RS1Data_E :
                     (RS1Data_E == 32'h8000_0000 && RS2Data_E == 32'hFFFF_FFFF) ?
                         32'd0 : signed_rem) :
                (ALUCtrl_E == ALU_REMU) ?
                    (RS2Data_E == 32'd0 ? RS1Data_E : RS1Data_E % RS2Data_E) :
                    DivResult_E;
        end else begin : g_iter_div
            assign division_result = DivResult_E;
        end
    endgenerate

    always @* begin
        if (Jump_E || Jalr_E) begin
            ALUResult_E = PC_E + 32'd4;
        end else begin
            case (ALUCtrl_E)
                ALU_ADD:    ALUResult_E = operand_a + operand_b;
                ALU_SUB:    ALUResult_E = operand_a - operand_b;
                ALU_MUL:    ALUResult_E = mul_full[31:0];
                ALU_AND:    ALUResult_E = operand_a & operand_b;
                ALU_OR:     ALUResult_E = operand_a | operand_b;
                ALU_XOR:    ALUResult_E = operand_a ^ operand_b;
                ALU_SLL:    ALUResult_E = operand_a << operand_b[4:0];
                ALU_SRL:    ALUResult_E = operand_a >> operand_b[4:0];
                ALU_SRA:    ALUResult_E = $signed(operand_a) >>> operand_b[4:0];
                ALU_SLT:    ALUResult_E = ($signed(operand_a) < $signed(operand_b)) ? 32'd1 : 32'd0;
                ALU_SLTU:   ALUResult_E = (operand_a < operand_b) ? 32'd1 : 32'd0;
                ALU_MULH:   ALUResult_E = mul_full[63:32];
                ALU_MULHSU: ALUResult_E = mul_full[63:32];
                ALU_MULHU:  ALUResult_E = mul_full[63:32];
                ALU_DIV, ALU_DIVU, ALU_REM, ALU_REMU:
                            ALUResult_E = division_result;
                default:    ALUResult_E = 32'd0;
            endcase
        end
    end

    assign Zero_E = (ALUResult_E == 32'd0);
    assign BranchTarget_E = Jalr_E ? ((RS1Data_E + Imm_E) & 32'hFFFF_FFFE) :
                                     (PC_E + Imm_E);

    reg branch_condition;
    always @* begin
        case (BranchFunct3_E)
            3'b000: branch_condition = (RS1Data_E == RS2Data_E);
            3'b001: branch_condition = (RS1Data_E != RS2Data_E);
            3'b100: branch_condition = ($signed(RS1Data_E) < $signed(RS2Data_E));
            3'b101: branch_condition = ($signed(RS1Data_E) >= $signed(RS2Data_E));
            3'b110: branch_condition = (RS1Data_E < RS2Data_E);
            3'b111: branch_condition = (RS1Data_E >= RS2Data_E);
            default: branch_condition = 1'b0;
        endcase
    end
    assign BranchTaken_E = Branch_E && branch_condition;
    assign TargetMisaligned_E = (Jump_E || Jalr_E || BranchTaken_E) &&
                                (BranchTarget_E[1:0] != 2'b00);

endmodule
