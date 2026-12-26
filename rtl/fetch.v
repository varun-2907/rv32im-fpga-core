`timescale 1ns/1ps
// The fetch stage keeps the program counter and supplies instructions from memory.
module fetch #(
    parameter MEM_DEPTH = 256,     // Number of instruction words.
    parameter MEM_FILE  = "mem/program.mem" // Hex instruction-image filename.
)(
    input  wire        clk_F,        // Fetch-stage clock.
    input  wire        rst_F,        // Active-high reset.
    input  wire        stall_F,      // Hold PC and current instruction.
    input  wire        PCSrc_F,      // Select redirect target instead of PC+4.
    input  wire [31:0] BranchTarget_F,// Redirect address.

    output reg  [31:0] PC_F,         // Current program counter.
    output wire [31:0] Instr_F,      // Instruction at PC_F.
    output wire [31:0] PCPlus4_F     // Sequential next program counter.
);

    reg [31:0] imem [0:MEM_DEPTH-1]; // Instruction-memory array.

    integer m; // Loop index used to initialize and fill instruction memory.
    initial begin
        // Reading past the program should behave like a harmless NOP, not an unknown value.
        for (m = 0; m < MEM_DEPTH; m = m + 1)
            imem[m] = 32'h00000013;
        $readmemh(MEM_FILE, imem);
    end

    wire [31:0] word_index = PC_F[31:2]; // Converts a byte PC to a word index.
    assign PCPlus4_F = PC_F + 32'd4;
    assign Instr_F   = (PC_F[1:0] == 2'b00 && word_index < MEM_DEPTH) ?
                       imem[word_index] : 32'h00000013;

    always @(posedge clk_F or posedge rst_F) begin
        if (rst_F)
            PC_F <= 32'd0;
        else if (PCSrc_F)
            PC_F <= BranchTarget_F;
        else if (stall_F)
            PC_F <= PC_F;
        else
            PC_F <= PCPlus4_F;
    end

endmodule
