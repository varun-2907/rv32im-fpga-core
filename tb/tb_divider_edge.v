`timescale 1ns/1ps
module tb_divider_edge;
    reg clk;             // Divider clock.
    reg rst;             // Divider reset.
    reg cancel;          // Aborts an active operation.
    reg start;           // Starts a new division.
    reg acknowledge;     // Consumes the result.
    reg signed_mode;     // Selects signed division.
    reg remainder_mode;  // Requests remainder output.
    reg [31:0] dividend; // Test dividend.
    reg [31:0] divisor;  // Test divisor.
    wire busy;           // Divider busy flag.
    wire done;           // Divider result-ready flag.
    wire [31:0] result;  // Observed quotient or remainder.

    integer errors;

    rv32m_divider dut (
        .clk(clk), .rst(rst), .cancel(cancel), .start(start),
        .acknowledge(acknowledge), .signed_mode(signed_mode),
        .remainder_mode(remainder_mode), .dividend(dividend),
        .divisor(divisor), .busy(busy), .done(done), .result(result)
    );

    always #5 clk = ~clk;

    task run_case;
        input [127:0] name;
        input [31:0] a;
        input [31:0] b;
        input signed_case;
        input rem_case;
        input [31:0] expected;
        begin
            @(negedge clk);
            dividend = a;
            divisor = b;
            signed_mode = signed_case;
            remainder_mode = rem_case;
            acknowledge = 1'b0;
            start = 1'b1;
            @(negedge clk);
            start = 1'b0;
            if (b != 0 && !(signed_case && a == 32'h80000000 && b == 32'hffffffff)) begin
                while (!done) @(negedge clk);
            end else begin
                @(negedge clk);
            end
            if (result !== expected) begin
                $display("FAIL: %0s got=%h expected=%h", name, result, expected);
                errors = errors + 1;
            end else begin
                $display("PASS: %0s = %h", name, result);
            end
            acknowledge = 1'b1;
            @(negedge clk);
            acknowledge = 1'b0;
        end
    endtask

    initial begin
        $dumpfile("tb_divider_edge.vcd");
        $dumpvars(0, tb_divider_edge);
        clk = 0;
        rst = 1;
        cancel = 0;
        start = 0;
        acknowledge = 0;
        signed_mode = 0;
        remainder_mode = 0;
        dividend = 0;
        divisor = 0;
        errors = 0;

        repeat (2) @(negedge clk);
        rst = 0;

        run_case("signed divide by zero", 32'hffff_fffd, 32'd0, 1, 0, 32'hffff_ffff);
        run_case("signed remainder by zero", 32'hffff_fffd, 32'd0, 1, 1, 32'hffff_fffd);
        run_case("unsigned divide by zero", 32'h8000_0000, 32'd0, 0, 0, 32'hffff_ffff);
        run_case("unsigned remainder by zero", 32'h8000_0000, 32'd0, 0, 1, 32'h8000_0000);
        run_case("signed min divided by minus one", 32'h8000_0000, 32'hffff_ffff, 1, 0, 32'h8000_0000);
        run_case("signed min remainder minus one", 32'h8000_0000, 32'hffff_ffff, 1, 1, 32'd0);
        run_case("signed negative quotient", 32'hffff_fff9, 32'd3, 1, 0, 32'hffff_fffe);
        run_case("signed negative remainder", 32'hffff_fff9, 32'd3, 1, 1, 32'hffff_ffff);
        run_case("signed divisor negative", 32'd7, 32'hffff_fffd, 1, 0, 32'hffff_fffe);
        run_case("unsigned maximum divide", 32'hffff_fffe, 32'd2, 0, 0, 32'h7fff_ffff);
        run_case("unsigned maximum remainder", 32'hffff_fffe, 32'd3, 0, 1, 32'd2);

            // Cancelling mid-operation should leave the divider idle.
            @(negedge clk);
            dividend = 32'hffff_fffe;
            divisor = 32'd3;
            signed_mode = 1'b0;
            remainder_mode = 1'b0;
            start = 1'b1;
            @(negedge clk);
            start = 1'b0;
            repeat (5) @(negedge clk);
            cancel = 1'b1;
            @(negedge clk);
            cancel = 1'b0;
            @(negedge clk);
            if (busy || done) begin
                $display("FAIL: divider cancel did not clear busy/done");
                errors = errors + 1;
            end else begin
                $display("PASS: divider cancel clears active operation");
            end

            // Reset should dominate a division that is still running.
            @(negedge clk);
            dividend = 32'h8000_0001;
            divisor = 32'd17;
            signed_mode = 1'b1;
            remainder_mode = 1'b0;
            start = 1'b1;
            @(negedge clk);
            start = 1'b0;
            repeat (8) @(negedge clk);
            rst = 1'b1;
            @(negedge clk);
            rst = 1'b0;
            if (busy || done || result !== 32'd0) begin
                $display("FAIL: divider reset state got busy=%b done=%b result=%h",
                         busy, done, result);
                errors = errors + 1;
            end else begin
                $display("PASS: divider reset clears busy, done, and result");
            end

        if (errors == 0)
            $display("PASS: divider edge-case validation");
        else
            $display("FAIL: %0d divider edge test(s) failed", errors);
        $finish;
    end
endmodule
