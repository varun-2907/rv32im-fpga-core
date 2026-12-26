`timescale 1ns/1ps
// Unintegrated scaffolding for future RISC-V ACT4 compliance testing.
// It is not registered in the automated regression suite.
module tb_compliance #(
    parameter IMAGE_FILE = "build/compliance/test.mem",
    parameter IMEM_DEPTH = 8192,
    parameter DMEM_DEPTH = 8192,
    parameter TIMEOUT_CYCLES = 1000000,
    parameter STATUS_REGISTER = 31,
    parameter PASS_VALUE = 32'd1,
    parameter FAIL_VALUE = 32'd2
);
    reg clk;
    reg rst;
    wire halted;
    integer cycle_count;
    integer status_fd;
    integer register_fd;
    integer signature_fd;
    integer i;
    integer sig_start;
    integer sig_words;
    integer has_sig_start;
    integer has_sig_words;

    riscv_pipe #(
        .MEM_FILE(IMAGE_FILE),
        .IMEM_DEPTH(IMEM_DEPTH),
        .DMEM_DEPTH(DMEM_DEPTH),
        .DMEM_FILE(IMAGE_FILE)
    ) dut (
        .clk(clk),
        .rst(rst),
        .switches(8'd0),
        .leds(),
        .halted(halted)
    );

    always #5 clk = ~clk;

    initial begin
        $dumpfile("tb_compliance.vcd");
        $dumpvars(0, tb_compliance);
        clk = 1'b0;
        rst = 1'b1;
        sig_start = 0;
        sig_words = 0;
        has_sig_start = $value$plusargs("sig_start=%d", sig_start);
        has_sig_words = $value$plusargs("sig_words=%d", sig_words);
        if (has_sig_start != has_sig_words) begin
            $display("ERROR: +sig_start and +sig_words must be supplied together");
            $finish;
        end

        @(negedge clk);
        rst = 1'b0;
        cycle_count = 0;
        while (!halted && cycle_count < TIMEOUT_CYCLES) begin
            @(negedge clk);
            cycle_count = cycle_count + 1;
        end
        repeat (5) @(negedge clk);

        register_fd = $fopen("build/compliance/registers.hex", "w");
        if (register_fd == 0) begin
            $display("ERROR: cannot open build/compliance/registers.hex");
            $finish;
        end
        for (i = 0; i < 32; i = i + 1) begin
            if (i == 0)
                $fdisplay(register_fd, "%08x", 32'd0);
            else
                $fdisplay(register_fd, "%08x", dut.u_decode.regfile[i]);
        end
        $fclose(register_fd);

        if (sig_start < 0 || sig_words < 0 ||
            sig_start + sig_words > DMEM_DEPTH) begin
            $display("ERROR: signature range exceeds data memory");
            $finish;
        end
        signature_fd = $fopen("build/compliance/signature.hex", "w");
        if (signature_fd == 0) begin
            $display("ERROR: cannot open build/compliance/signature.hex");
            $finish;
        end
        for (i = 0; i < sig_words; i = i + 1)
            $fdisplay(signature_fd, "%08x", dut.u_memory.dmem[sig_start + i]);
        $fclose(signature_fd);

        status_fd = $fopen("build/compliance/status.txt", "w");
        if (status_fd == 0) begin
            $display("ERROR: cannot open build/compliance/status.txt");
            $finish;
        end
        if (!halted) begin
            $display("COMPLIANCE_STATUS: TIMEOUT after %0d cycles", cycle_count);
            $fdisplay(status_fd, "TIMEOUT");
        end else if (dut.u_decode.regfile[STATUS_REGISTER] === PASS_VALUE) begin
            $display("COMPLIANCE_STATUS: PASS");
            $fdisplay(status_fd, "PASS");
        end else if (dut.u_decode.regfile[STATUS_REGISTER] === FAIL_VALUE) begin
            $display("COMPLIANCE_STATUS: FAIL");
            $fdisplay(status_fd, "FAIL");
        end else begin
            $display("COMPLIANCE_STATUS: HALTED_WITHOUT_RESULT");
            $fdisplay(status_fd, "HALTED_WITHOUT_RESULT");
        end
        $fclose(status_fd);
        $finish;
    end
endmodule
