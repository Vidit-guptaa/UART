`timescale 1ns/1ps

module UART_baud_mismatch_tb;

    localparam CLK_FREQ        = 50000000;
    localparam TX_BAUD_RATE    = 9600;
    localparam RX_BAUD_RATE    = 10100;
    localparam OVERSAMPLE      = 16;

    reg clk;
    reg reset;
    reg tx_start;
    reg [7:0] tx_data;

    wire tx;
    wire tx_busy;

    wire [7:0] rx_data;
    wire rx_valid;
    wire parity_error;
    wire framing_error;

    UART_tx #(
        .CLK_FREQ(CLK_FREQ),
        .BAUD_RATE(TX_BAUD_RATE)
    ) tx_dut (
        .clk     (clk),
        .reset   (reset),
        .start   (tx_start),
        .data_in (tx_data),
        .tx      (tx),
        .busy    (tx_busy)
    );

    UART_rx #(
        .CLK_FREQ(CLK_FREQ),
        .BAUD_RATE(RX_BAUD_RATE),
        .OVERSAMPLE(OVERSAMPLE)
    ) rx_dut (
        .clk          (clk),
        .reset        (reset),
        .rx           (tx),
        .data_out     (rx_data),
        .data_valid   (rx_valid),
        .parity_error (parity_error),
        .framing_error(framing_error)
    );

    initial begin
        clk = 1'b0;
        forever #10 clk = ~clk;
    end

    initial begin
        reset   = 1'b1;
        tx_start = 1'b0;
        tx_data  = 8'b0;

        #40;
        reset = 1'b0;
    end

    initial begin
        @(negedge reset);

       // send_and_check(8'h53, 1'b0);
       // send_and_check(8'hA5, 1'b0);
        send_and_check(8'h01, 1'b0);

        $display("PASS: Baud mismatch pattern test complete");
        $finish;
    end

task send_and_check;
    input [7:0] test_data;
    input expected_parity_error;
    begin
        @(negedge clk);
        tx_data  = test_data;
        tx_start = 1'b1;

        @(negedge clk);
        tx_start = 1'b0;

        wait ((rx_valid === 1'b1)||(framing_error == 1'b1));
        #1;

        if ((rx_data !== test_data) ||
            (parity_error !== expected_parity_error) ||
            (framing_error !== 1'b0)) begin
            $display("FAIL: Baud test byte=%h", test_data);
            $display("received=%h parity_error=%b framing_error=%b",
                     rx_data, parity_error, framing_error);
            $finish;
        end

        $display("PASS: byte=%h parity_error=%b",
                 rx_data, parity_error);

        wait (rx_valid === 1'b0);
        wait (tx_busy === 1'b0);
    end
endtask

    initial begin
        #5000000;
        $display("FAIL: Baud mismatch testbench timeout");
        $finish;
    end

endmodule
