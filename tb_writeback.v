`timescale 1ns/1ps
module tb_writeback;

    reg MemToReg_W;         // Select memory data when high.
    reg RegWrite_W_in;      // Incoming register-write request.
    reg [31:0] ALUResult_W; // ALU candidate.
    reg [31:0] ReadData_W;  // Memory candidate.
    reg [4:0] RD_W_in;      // Incoming destination register.

    wire [31:0] WriteData_W;
    wire RegWrite_W;
    wire [4:0] RD_W;

    integer errors;

    writeback dut (
        .MemToReg_W(MemToReg_W), .ALUResult_W(ALUResult_W), .ReadData_W(ReadData_W),
        .RegWrite_W_in(RegWrite_W_in), .RD_W_in(RD_W_in),
        .WriteData_W(WriteData_W), .RegWrite_W(RegWrite_W), .RD_W(RD_W)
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
        $dumpfile("tb_writeback.vcd");
        $dumpvars(0, tb_writeback);
    end

    initial begin
        errors = 0;

        // Arithmetic instructions forward the ALU result.
        MemToReg_W = 0; ALUResult_W = 32'd99; ReadData_W = 32'd1;
        RegWrite_W_in = 1; RD_W_in = 5'd3;
        #1;
        check("ALU path selects ALUResult", WriteData_W, 32'd99);
        if (RegWrite_W !== 1'b1 || RD_W !== 5'd3) begin
            $display("FAIL: RegWrite_W/RD_W passthrough mismatch");
            errors = errors + 1;
        end else begin
            $display("PASS: RegWrite_W/RD_W passthrough correct");
        end

        // A load instruction forwards memory data instead.
        MemToReg_W = 1; ALUResult_W = 32'd99; ReadData_W = 32'd42;
        RegWrite_W_in = 1; RD_W_in = 5'd7;
        #1;
        check("MEM path selects ReadData", WriteData_W, 32'd42);

        // Instructions without register writes should not enable writeback.
        RegWrite_W_in = 0; RD_W_in = 5'd0;
        #1;
        if (RegWrite_W !== 1'b0) begin
            $display("FAIL: RegWrite_W should be 0 for sw/beq");
            errors = errors + 1;
        end else begin
            $display("PASS: RegWrite_W=0 for sw/beq");
        end

        if (errors == 0)
            $display("\n=== WRITEBACK TESTBENCH: ALL TESTS PASSED ===");
        else
            $display("\n=== WRITEBACK TESTBENCH: %0d TEST(S) FAILED ===", errors);

        $finish;
    end

endmodule
