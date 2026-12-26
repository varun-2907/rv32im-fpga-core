`timescale 1ns/1ps
module tb_clock_control;
    reg clk;
    reg rst;
    reg single_step_mode;
    reg step_button;
    wire core_clk;
    integer board_edges;
    integer core_edges;
    integer last_core_board_edge;
    integer period_errors;
    integer expected_period;
    integer base_edges;

    rv32im_clock_control #(
        .BOARD_CLK_HZ(100),
        .SLOW_CORE_HZ(10),
        .DEBOUNCE_CYCLES(3)
    ) dut (
        .clk(clk),
        .rst(rst),
        .single_step_mode(single_step_mode),
        .step_button(step_button),
        .core_clk(core_clk)
    );

    always #5 clk = ~clk;

    always @(posedge clk)
        board_edges = board_edges + 1;

    always @(posedge core_clk) begin
        core_edges = core_edges + 1;
        if (expected_period != 0 && core_edges > 1 &&
            board_edges - last_core_board_edge != expected_period)
            period_errors = period_errors + 1;
        last_core_board_edge = board_edges;
    end

    initial begin
        $dumpfile("tb_clock_control.vcd");
        $dumpvars(0, tb_clock_control);

        clk = 0;
        rst = 1;
        single_step_mode = 0;
        step_button = 0;
        board_edges = 0;
        core_edges = 0;
        last_core_board_edge = 0;
        period_errors = 0;
        expected_period = 10;

        repeat (3) @(negedge clk);
        rst = 0;
        repeat (45) @(negedge clk);
        if (core_edges < 3 || period_errors != 0) begin
            $display("FAIL: divider edges=%0d period errors=%0d",
                     core_edges, period_errors);
            $finish;
        end

        expected_period = 0;
        single_step_mode = 1;
        repeat (12) @(negedge clk);
        if (dut.active_step_mode !== 1'b1) begin
            $display("FAIL: synchronized mode did not enter single-step");
            $finish;
        end

        base_edges = core_edges;
        step_button = 1;
        repeat (1) @(negedge clk);
        step_button = 0;
        repeat (1) @(negedge clk);
        step_button = 1;
        repeat (1) @(negedge clk);
        step_button = 0;
        repeat (12) @(negedge clk);
        if (core_edges != base_edges) begin
            $display("FAIL: button bounce caused a step");
            $finish;
        end

        step_button = 1;
        repeat (20) @(negedge clk);
        if (core_edges != base_edges + 1) begin
            $display("FAIL: held button produced %0d steps",
                     core_edges - base_edges);
            $finish;
        end

        step_button = 0;
        repeat (12) @(negedge clk);
        step_button = 1;
        repeat (20) @(negedge clk);
        if (core_edges != base_edges + 2) begin
            $display("FAIL: second press did not produce exactly one step");
            $finish;
        end

        step_button = 0;
        repeat (12) @(negedge clk);
        rst = 1;
        #1;
        if (core_clk !== 1'b0) begin
            $display("FAIL: reset did not clear the generated clock");
            $finish;
        end
        repeat (2) @(negedge clk);
        rst = 0;
        repeat (10) @(negedge clk);
        if (core_edges != base_edges + 2) begin
            $display("FAIL: reset or mode transition produced an extra step");
            $finish;
        end

        single_step_mode = 0;
        repeat (45) @(negedge clk);
        if (core_edges <= base_edges + 2) begin
            $display("FAIL: returning to free-run did not advance the clock");
            $finish;
        end

        $display("PASS: divider, mode switching, debounce, single-step, and reset");
        $finish;
    end
endmodule
