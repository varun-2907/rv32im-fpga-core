`timescale 1ns/1ps
// Handle byte-addressable memory accesses and the FPGA LED and switch registers.
module memory_stage #(
    parameter MEM_DEPTH = 256, // Number of words in data memory.
    parameter MEM_FILE = "" // Optional initialization image for simulation.
)(
    input  wire        clk_M,       // Memory-stage clock.
    input  wire        rst_M,       // Resets LEDs and state.
    input  wire        MemRead_M,   // Enables a read operation.
    input  wire        MemWrite_M,  // Enables a write operation.
    input  wire [31:0] ALUResult_M, // Memory or MMIO address.
    input  wire [31:0] WriteData_M, // Value to write.
    input  wire [2:0]  MemFunct3_M, // Byte, halfword, or word access type.
    input  wire [7:0]  Switches_M,  // Physical switch input.

    output wire [31:0] ReadData_M, // Memory or MMIO read result.
    output reg  [7:0]  LEDs_M,     // Physical LED output register.
    output wire        AccessFault_M // Invalid address or access-width fault.
);

    localparam [31:0] GPIO_LED_ADDR = 32'h1000_0010; // Memory-mapped LED register.
    localparam [31:0] GPIO_SWITCH_ADDR = 32'h1000_0014; // Memory-mapped switch register.

    reg [31:0] dmem [0:MEM_DEPTH-1]; // Word-addressable data-memory storage.

    integer k; // Loop index used to clear data memory.
    initial begin
        for (k = 0; k < MEM_DEPTH; k = k + 1)
            dmem[k] = 32'd0;
        if (MEM_FILE != "")
            $readmemh(MEM_FILE, dmem);
    end

    wire [31:0] word_addr = {2'b00, ALUResult_M[31:2]}; // Zero-extended word index for full-width bounds checks.
    wire IsMMIO = ALUResult_M == GPIO_LED_ADDR || // True for mapped LED or switch registers.
                  ALUResult_M == GPIO_SWITCH_ADDR;
    wire MisalignedAccess = (MemFunct3_M == 3'b001 && ALUResult_M[0]) ||
                            (MemFunct3_M == 3'b010 && ALUResult_M[1:0] != 2'b00) ||
                            (IsMMIO && ALUResult_M[1:0] != 2'b00);
    wire OutOfRange = !IsMMIO && word_addr >= MEM_DEPTH;
    assign AccessFault_M = (MemRead_M || MemWrite_M) &&
                           (MisalignedAccess || OutOfRange);
    wire [31:0] read_word = (word_addr < MEM_DEPTH) ? dmem[word_addr] : 32'd0;
    wire [7:0] read_byte = (ALUResult_M[1:0] == 2'd0) ? read_word[7:0] :
                           (ALUResult_M[1:0] == 2'd1) ? read_word[15:8] :
                           (ALUResult_M[1:0] == 2'd2) ? read_word[23:16] :
                                                        read_word[31:24];
    wire [15:0] read_half = ALUResult_M[1] ? read_word[31:16] : read_word[15:0];

    assign ReadData_M = !MemRead_M ? 32'd0 :
                        AccessFault_M ? 32'd0 :
                        (ALUResult_M == GPIO_LED_ADDR) ? {24'd0, LEDs_M} :
                        (ALUResult_M == GPIO_SWITCH_ADDR) ? {24'd0, Switches_M} :
                        (word_addr >= MEM_DEPTH) ? 32'd0 :
                        (MemFunct3_M == 3'b000) ? {{24{read_byte[7]}}, read_byte} :
                        (MemFunct3_M == 3'b001) ? {{16{read_half[15]}}, read_half} :
                        (MemFunct3_M == 3'b010) ? read_word :
                        (MemFunct3_M == 3'b100) ? {24'd0, read_byte} :
                        (MemFunct3_M == 3'b101) ? {16'd0, read_half} : 32'd0;

    always @(posedge clk_M or posedge rst_M) begin
        if (rst_M) begin
            LEDs_M <= 8'd0;
        end else if (MemWrite_M && !AccessFault_M && ALUResult_M == GPIO_LED_ADDR) begin
            LEDs_M <= WriteData_M[7:0];
        end else if (MemWrite_M && !AccessFault_M &&
                     ALUResult_M != GPIO_LED_ADDR &&
                     ALUResult_M != GPIO_SWITCH_ADDR &&
                     word_addr < MEM_DEPTH) begin
            case (MemFunct3_M)
                3'b000: begin
                    case (ALUResult_M[1:0])
                        2'd0: dmem[word_addr][7:0]   <= WriteData_M[7:0];
                        2'd1: dmem[word_addr][15:8]  <= WriteData_M[7:0];
                        2'd2: dmem[word_addr][23:16] <= WriteData_M[7:0];
                        2'd3: dmem[word_addr][31:24] <= WriteData_M[7:0];
                    endcase
                end
                3'b001: begin
                    if (ALUResult_M[1])
                        dmem[word_addr][31:16] <= WriteData_M[15:0];
                    else
                        dmem[word_addr][15:0] <= WriteData_M[15:0];
                end
                3'b010: dmem[word_addr] <= WriteData_M;
            endcase
        end
    end

    initial LEDs_M = 8'd0;

endmodule
