`timescale 1ns/1ps

module UART_tx_tb;

    reg clk;
    reg reset;
    reg start;
    reg [7:0] data_in;

    wire tx;
    wire busy;

    localparam CLK_FREQ = 50000000;
    localparam BAUD_RATE = 9600;
    localparam CLKS_PER_BIT = CLK_FREQ / BAUD_RATE;

    localparam [7:0] EXPECTED_DATA = 8'h01;

    UART_tx #(
        .CLK_FREQ(CLK_FREQ),
        .BAUD_RATE(BAUD_RATE)
    ) dut (
        .clk     (clk),
        .reset   (reset),
        .start   (start),
        .data_in (data_in),
        .tx      (tx),
        .busy    (busy)
    );

    initial begin
        clk = 0;
        forever #10 clk = ~clk;
    end

    initial begin
        reset  = 1;
        start  = 0;
        data_in = 0;

        #40;
        reset = 0;
    end

    //Providing Stumulus
        task test_tx_sequence;
        begin
            // Wait for reset release, then drive away from clock edges
            @(negedge reset);
            @(posedge clk);
            @(negedge clk);

            data_in = EXPECTED_DATA;
            start   = 1'b1;
            @(negedge clk);
            start = 1'b0;

            if ((busy !== 1'b1) || (tx !== 1'b0)) begin
                $display("FAIL: TX did not start correctly");
                $display("busy=%b tx=%b", busy, tx);
                $finish;
            end else begin
                $display("PASS: test_start_and_busy");
            end

            // Wait for completion and confirm TX stays idle
            wait (busy == 1'b0);
            repeat (2) @(posedge clk);

            if ((busy !== 1'b0) || (tx !== 1'b1)) begin
                $display("FAIL: TX did not remain idle after the frame");
                $finish;
            end else begin
                $display("PASS: test_tx_idle_after_frame");
            end

            test_reset_during_tx();
            $display("PASS: test_tx_sequence");
        end
    endtask

    initial begin
        test_tx_sequence();
        $finish;
    end

    initial begin
        test_tx_frame(EXPECTED_DATA);
    end

    initial begin
        test_busy_request_ignored();
    end    

    // Stop the simulation if TX gets stuck
    initial begin
        #2000000;
        $display("FAIL: Testbench timeout");
        $finish;
    end

    //Bits monitor
        task test_tx_frame;
        input [7:0] expected_data;
        integer bit_index;
        begin
            // The falling edge of TX marks the start bit
            @(negedge tx);

            // Check the start bit at its center
            repeat (CLKS_PER_BIT / 2) @(posedge clk);
            if (tx !== 1'b0) begin
                $display("FAIL: Start bit was not low at its center");
                $finish;
            end

            // Check data bits, LSB first
            for (bit_index = 0; bit_index < 8; bit_index = bit_index + 1) begin
                repeat (CLKS_PER_BIT) @(posedge clk);
                if (tx !== expected_data[bit_index]) begin
                    $display("FAIL: Data bit %0d mismatch", bit_index);
                    $display("Expected=%b Got=%b",
                             expected_data[bit_index], tx);
                    $finish;
                end
            end

            // Check even parity, then the stop bit
            repeat (CLKS_PER_BIT) @(posedge clk);
            if (tx !== (^expected_data)) begin
                $display("FAIL: Parity bit mismatch");
                $display("Expected=%b Got=%b", ^expected_data, tx);
                $finish;
            end

            repeat (CLKS_PER_BIT) @(posedge clk);
            if (tx !== 1'b1) begin
                $display("FAIL: Stop bit was not high at its center");
                $finish;
            end

            $display("PASS: test_tx_frame");
        end
    endtask

    //Start request ignored during active transmission
        task test_busy_request_ignored;
        begin
            // Wait until a frame is active
            @(posedge busy);

            // Let the original start pulse finish
            repeat (2) @(negedge clk);

            // Request another byte while TX is busy
            data_in = 8'hA5;
            start   = 1'b1;
            @(negedge clk);
            start = 1'b0;

            if (busy !== 1'b1) begin
                $display("FAIL: Busy request changed the active transfer");
                $finish;
            end else begin
                $display("PASS: test_busy_request_ignored");
            end
        end
    endtask

    // Start another frame, then reset during its start bit
    task test_reset_during_tx;
        begin
            // Start a second frame
            @(negedge clk);
            data_in = 8'hA5;
            start   = 1'b1;

            @(negedge clk);
            start = 1'b0;

            if ((busy !== 1'b1) || (tx !== 1'b0)) begin
                $display("FAIL: Second frame did not start");
                $finish;
            end

            // Reset during the start bit
            repeat (3) @(negedge clk);
            reset = 1'b1;
            #1;

            if ((busy !== 1'b0) || (tx !== 1'b1)) begin
                $display("FAIL: Asynchronous reset did not stop TX");
                $display("busy=%b tx=%b", busy, tx);
                $finish;
            end else begin
                $display("PASS: test_reset_during_tx");
            end

            reset = 1'b0;
        end
    endtask

endmodule
 
