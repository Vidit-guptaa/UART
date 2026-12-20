`timescale 1ns/1ps

module UART_main_tb;

    localparam CLK_FREQ   = 50000000;
    localparam BAUD_RATE  = 9600;
    localparam OVERSAMPLE = 16;

    reg clk;
    reg reset;
    reg tx_start;
    reg [7:0] tx_data;

    wire tx_serial;
    wire tx_busy;

    wire [7:0] rx_data;
    wire rx_valid;
    wire parity_error;
    wire framing_error;

    UART_tx #(
        .CLK_FREQ(CLK_FREQ),
        .BAUD_RATE(BAUD_RATE)
    ) transmitter (
        .clk     (clk),
        .reset   (reset),
        .start   (tx_start),
        .data_in (tx_data),
        .tx      (tx_serial),
        .busy    (tx_busy)
    );

    UART_rx #(
        .CLK_FREQ(CLK_FREQ),
        .BAUD_RATE(BAUD_RATE),
        .OVERSAMPLE(OVERSAMPLE)
    ) receiver (
        .clk           (clk),
        .reset         (reset),
        .rx            (tx_serial),
        .data_out      (rx_data),
        .data_valid    (rx_valid),
        .parity_error  (parity_error),
        .framing_error (framing_error)
    );

    initial begin
        clk = 0;
        forever #10 clk = ~clk;
    end

    initial begin
        reset    = 1;
        tx_start = 0;
        tx_data  = 0;

        #40;
        reset = 0;
    end

    task send_and_check_byte;
        input [7:0] expected_data;
        begin
            // Drive a one-clock start request away from the sampling edge
            @(negedge clk);
            tx_data  = expected_data;
            tx_start = 1'b1;

            @(negedge clk);
            tx_start = 1'b0;

            // Wait for the receiver's completion or error pulse
            wait (rx_valid || parity_error || framing_error);

            if ((rx_valid !== 1'b1) ||
                (rx_data !== expected_data) ||
                (parity_error !== 1'b0) ||
                (framing_error !== 1'b0)) begin
                $display("FAIL: UART loopback byte mismatch");
                $display("Expected=%h Got=%h valid=%b parity_error=%b framing_error=%b",
                         expected_data, rx_data, rx_valid,
                         parity_error, framing_error);
                $finish;
            end else begin
                $display("PASS: UART loopback byte=%h", expected_data);
            end

            // Wait until TX finishes its full stop bit
            wait (tx_busy == 1'b0);
            repeat (2) @(posedge clk);
        end
    endtask

    initial begin
        @(negedge reset);
        @(posedge clk);
        @(negedge clk);

        send_and_check_byte(8'h53); 
        send_and_check_byte(8'h00);
        send_and_check_byte(8'hFF);
        send_and_check_byte(8'h01);
        $finish;
    end

    initial begin
        #6000000;
        $display("FAIL: UART loopback testbench timeout");
        $finish;
    end

endmodule
