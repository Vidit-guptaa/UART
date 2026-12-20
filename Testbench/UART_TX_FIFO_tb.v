`timescale 1ns/1ps

module UART_TX_FIFO_tb;

    localparam CLK_FREQ   = 50000000;
    localparam BAUD_RATE  = 9600;
    localparam OVERSAMPLE = 16;
    localparam FIFO_DEPTH = 16;

    reg clk;
    reg reset;
    reg tx_wr_en;
    reg [7:0] tx_wr_data;

    wire tx;
    wire tx_busy;
    wire tx_fifo_full;
    wire tx_fifo_empty;

    wire [7:0] rx_data;
    wire rx_valid;
    wire parity_error;
    wire framing_error;

    UART_TX_FIFO #(
        .CLK_FREQ(CLK_FREQ),
        .BAUD_RATE(BAUD_RATE),
        .FIFO_DEPTH(FIFO_DEPTH)
    ) tx_path (
        .clk           (clk),
        .reset         (reset),
        .tx_wr_en      (tx_wr_en),
        .tx_wr_data    (tx_wr_data),
        .tx            (tx),
        .tx_busy       (tx_busy),
        .tx_fifo_full  (tx_fifo_full),
        .tx_fifo_empty (tx_fifo_empty)
    );

    UART_rx #(
        .CLK_FREQ(CLK_FREQ),
        .BAUD_RATE(BAUD_RATE),
        .OVERSAMPLE(OVERSAMPLE)
    ) receiver (
        .clk           (clk),
        .reset         (reset),
        .rx            (tx),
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
        reset     = 1;
        tx_wr_en  = 0;
        tx_wr_data = 0;

        #40;
        reset = 0;
    end

    task enqueue_byte;
        input [7:0] value;
        begin
            // Drive the write request away from the sampling edge
            @(negedge clk);

            if (tx_fifo_full !== 1'b0) begin
                $display("FAIL: TX FIFO was full before enqueue");
                $finish;
            end else begin
                tx_wr_data = value;
                tx_wr_en   = 1'b1;

                // FIFO accepts the byte on the next rising edge
                @(negedge clk);
                tx_wr_en = 1'b0;
                $display("Queued byte=%h", value);
            end
        end
    endtask

    task check_received_byte;
        input [7:0] expected_data;
        begin

            // Clear the previous one-clock status pulse before waiting again
            wait ((rx_valid === 1'b0) &&
                  (parity_error === 1'b0) &&
                  (framing_error === 1'b0));

            // Wait for receiver completion or an error
            wait (rx_valid || parity_error || framing_error);

            if ((rx_valid !== 1'b1) ||
                (rx_data !== expected_data) ||
                (parity_error !== 1'b0) ||
                (framing_error !== 1'b0)) begin
                $display("FAIL: Loopback data mismatch");
                $display("Expected=%h Got=%h valid=%b parity_error=%b framing_error=%b",
                         expected_data, rx_data, rx_valid,
                         parity_error, framing_error);
                $finish;
            end else begin
                $display("PASS: Received byte=%h", rx_data);
            end
        end
    endtask

    initial begin
        // Wait for reset release and start away from a clock edge
        @(negedge reset);
        @(posedge clk);
        @(negedge clk);

        if ((tx_fifo_empty !== 1'b1) ||
            (tx_fifo_full !== 1'b0)) begin
            $display("FAIL: TX FIFO reset status is incorrect");
            $finish;
        end

        // Queue varied bytes; the controller may begin transmitting
        // while the remaining bytes are still being enqueued.
        enqueue_byte(8'h53);
        enqueue_byte(8'h00);
        enqueue_byte(8'hFF);
        enqueue_byte(8'h01);

        // The receiver should get them in FIFO order
        check_received_byte(8'h53);
        check_received_byte(8'h00);
        check_received_byte(8'hFF);
        check_received_byte(8'h01);

        // Wait for the last stop bit and controller handoff to finish
        wait (tx_busy == 1'b0);
        repeat (2) @(posedge clk);

        if (tx_fifo_empty !== 1'b1) begin
            $display("FAIL: TX FIFO should be empty after draining");
            $finish;
        end else begin
            $display("PASS: UART TX FIFO loopback test complete");
            $finish;
        end
    end

    initial begin
        #6000000;
        $display("FAIL: UART TX FIFO testbench timeout");
        $finish;
    end

endmodule
