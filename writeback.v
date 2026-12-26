`timescale 1ns/1ps
// Choose the value to write into the register file.
module writeback (
    input  wire        MemToReg_W, // Select memory data when high.
    input  wire [31:0] ALUResult_W,// Arithmetic or link result candidate.
    input  wire [31:0] ReadData_W, // Loaded-memory candidate.
    input  wire        RegWrite_W_in,// Register-write request.
    input  wire [4:0]  RD_W_in,    // Destination register index.

    output wire [31:0] WriteData_W,// Final value sent to the register file.
    output wire        RegWrite_W, // Final register-write enable.
    output wire [4:0]  RD_W        // Final destination register.
);

    assign WriteData_W = MemToReg_W ? ReadData_W : ALUResult_W;
    assign RegWrite_W   = RegWrite_W_in;
    assign RD_W         = RD_W_in;

endmodule
