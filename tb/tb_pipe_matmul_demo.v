`timescale 1ns/1ps
module tb_pipe_matmul_demo;
    reg clk;
    reg rst;
    wire [7:0] leds;
    integer errors;
    integer led_updates;
    reg [7:0] last_leds;

    riscv_pipe #(.MEM_FILE("mem/matmul_demo.mem")) dut (
        .clk(clk),
        .rst(rst),
        .switches(8'd0),
        .leds(leds),
        .halted()
    );

    always #5 clk = ~clk;

    always @(posedge clk) begin
        #1;
        if (leds !== last_leds) begin
            case (led_updates)
                0: if (leds !== 8'hFF) begin
                    $display("FAIL: started LED pattern got=%h expected=ff", leds);
                    errors = errors + 1;
                end
                1: if (leds !== 8'd19) begin
                    $display("FAIL: first result LED got=%0d expected=19", leds);
                    errors = errors + 1;
                end
                2: if (leds !== 8'd22) begin
                    $display("FAIL: second result LED got=%0d expected=22", leds);
                    errors = errors + 1;
                end
                3: if (leds !== 8'd43) begin
                    $display("FAIL: third result LED got=%0d expected=43", leds);
                    errors = errors + 1;
                end
                4: if (leds !== 8'd50) begin
                    $display("FAIL: fourth result LED got=%0d expected=50", leds);
                    errors = errors + 1;
                end
                default: begin
                    $display("FAIL: unexpected additional LED change to %h", leds);
                    errors = errors + 1;
                end
            endcase
            led_updates = led_updates + 1;
            last_leds = leds;
        end
    end

    task check_word;
        input integer index;
        input [31:0] expected;
        begin
            if (dut.u_memory.dmem[index] !== expected) begin
                $display("FAIL: dmem[%0d] got=%0d expected=%0d", index,
                         dut.u_memory.dmem[index], expected);
                errors = errors + 1;
            end
        end
    endtask

    initial begin
        $dumpfile("tb_pipe_matmul_demo.vcd");
        $dumpvars(0, tb_pipe_matmul_demo);
        errors = 0;
        led_updates = 0;
        last_leds = 8'd0;
        clk = 0;
        rst = 1;
        @(negedge clk);
        rst = 0;
        repeat (1500) @(negedge clk);

        if (dut.halted !== 1'b1) begin
            $display("FAIL: demo did not reach ECALL");
            errors = errors + 1;
        end
        if (led_updates != 5) begin
            $display("FAIL: saw %0d LED changes; expected started pattern plus 4 results",
                     led_updates);
            errors = errors + 1;
        end

        check_word(8, 32'd19);
        check_word(9, 32'd22);
        check_word(10, 32'd43);
        check_word(11, 32'd50);

        if (errors == 0)
            $display("PASS: pipelined matmul demo LED sequence and result memory");
        else
            $display("FAIL: %0d matmul demo check(s) failed", errors);
        $finish;
    end
endmodule
