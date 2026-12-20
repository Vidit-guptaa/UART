`timescale 1ns/1ps

module UART_SYSTEM_tb;

    localparam CLK_FREQ      = 50000000;
    localparam BAUD_RATE     = 9600;
    localparam OVERSAMPLE    = 16;
    localparam TX_FIFO_DEPTH = 4;
    localparam RX_FIFO_DEPTH = 4;

    reg clk;
    reg reset;

    reg tx_wr_en;
    reg [7:0] tx_wr_data;

    reg rx_rd_en;

    reg saw_rx_overflow;

    wire tx;
    wire tx_busy;
    wire tx_fifo_full;
    wire tx_fifo_empty;

    wire [7:0] rx_rd_data;
    wire rx_rd_valid;
    wire rx_fifo_full;
    wire rx_fifo_empty;
    wire parity_error;
    wire framing_error;
    wire rx_overflow;

    UART_SYSTEM #(
        .CLK_FREQ(CLK_FREQ),
        .BAUD_RATE(BAUD_RATE),
        .OVERSAMPLE(OVERSAMPLE),
        .TX_FIFO_DEPTH(TX_FIFO_DEPTH),
        .RX_FIFO_DEPTH(RX_FIFO_DEPTH)
    ) dut (
        .clk           (clk),
        .reset         (reset),
        .tx_wr_en      (tx_wr_en),
        .tx_wr_data    (tx_wr_data),
        .tx            (tx),
        .tx_busy       (tx_busy),
        .tx_fifo_full  (tx_fifo_full),
        .tx_fifo_empty (tx_fifo_empty),
        .rx            (tx),
        .rx_rd_en      (rx_rd_en),
        .rx_rd_data    (rx_rd_data),
        .rx_rd_valid   (rx_rd_valid),
        .rx_fifo_full  (rx_fifo_full),
        .rx_fifo_empty (rx_fifo_empty),
        .parity_error  (parity_error),
        .framing_error (framing_error),
        .rx_overflow   (rx_overflow)
    );

    initial begin
        clk = 0;
        forever #10 clk = ~clk;
    end

    initial begin
        reset     = 1;
        tx_wr_en  = 0;
        tx_wr_data = 0;
        rx_rd_en  = 0;

        #40;
        reset = 0;
    end

task enqueue_tx_byte;
    input [7:0] data;
    begin
        // Drive on a falling edge so inputs are stable at the next rising edge.
        @(negedge clk);

        if (tx_fifo_full !== 1'b0) begin
            $display("FAIL: TX FIFO is full; cannot enqueue %h", data);
            $finish;
        end

        tx_wr_data = data;
        tx_wr_en   = 1'b1;

        // The FIFO accepts the write on this rising edge.
        @(negedge clk);
        tx_wr_en = 1'b0;

        $display("Queued TX byte=%h", data);
    end
endtask

task read_rx_byte;
    input [7:0] expected;
    begin
        // Wait until the receiver has placed a byte in its FIFO.
        wait (rx_fifo_empty === 1'b0);

        // Request the FIFO read away from the active clock edge.
        @(negedge clk);
        rx_rd_en = 1'b1;

        // The FIFO updates rd_data and pulses rd_valid on the next rising edge.
        @(negedge clk);
        rx_rd_en = 1'b0;

        if ((rx_rd_valid !== 1'b1) || (rx_rd_data !== expected)) begin
            $display("FAIL: RX byte mismatch");
            $display("Expected=%h Got=%h valid=%b",
                     expected, rx_rd_data, rx_rd_valid);
            $finish;
        end

        $display("PASS: Received byte=%h", rx_rd_data);
    end
endtask

initial begin
    // Start only after reset has been released.
    @(negedge reset);

    enqueue_tx_byte(8'h53);
    enqueue_tx_byte(8'h00);
    enqueue_tx_byte(8'hFF);
    enqueue_tx_byte(8'h01);

    read_rx_byte(8'h53);
    read_rx_byte(8'h00);
    read_rx_byte(8'hFF);
    read_rx_byte(8'h01);

    wait (tx_busy === 1'b0);

    if ((tx_fifo_empty !== 1'b1) ||
        (rx_fifo_empty !== 1'b1) ||
        (parity_error !== 1'b0) ||
        (framing_error !== 1'b0) ||
        (rx_overflow !== 1'b0)) begin
        $display("FAIL: UART_SYSTEM final status check");
        $display("tx_empty=%b rx_empty=%b parity=%b framing=%b overflow=%b",
                 tx_fifo_empty, rx_fifo_empty,
                 parity_error, framing_error, rx_overflow);
        $finish;
    end

   $display("PASS: UART_SYSTEM loopback test complete");
   
   //RX OVERFLOW TEST
   // Reset the system so the overflow test starts with empty FIFOs.
   reset = 1'b1;
   #40;
   reset = 1'b0;
   saw_rx_overflow = 1'b0;

   // Send five frames without reading RX data.
   enqueue_tx_byte(8'h10);
   enqueue_tx_byte(8'h20);
   enqueue_tx_byte(8'h30);
   enqueue_tx_byte(8'h40);
   enqueue_tx_byte(8'h50);

   // Wait for the RX FIFO to fill and for the fifth frame to be handled.
   wait (rx_fifo_full === 1'b1);
   wait (saw_rx_overflow === 1'b1);

   if (rx_overflow !== 1'b0) begin
       $display("FAIL: RX overflow output did not return low");
       $finish;
   end

   read_rx_byte(8'h10);
   read_rx_byte(8'h20);
   read_rx_byte(8'h30);
   read_rx_byte(8'h40);

   if (rx_fifo_empty !== 1'b1) begin
       $display("FAIL: RX FIFO should be empty after reading its four stored bytes");
       $finish;
   end

   $display("PASS: RX FIFO preserved its first four bytes and dropped the fifth");
   $display("PASS: UART_SYSTEM RX FIFO overflow detected");

   //Transmit While Busy
   // Start a frame so the TX controller cannot drain the FIFO yet.
   reset = 1'b1;
   #40;
   reset = 1'b0;

   enqueue_tx_byte(8'hA0);
   wait (tx_busy === 1'b1);

   // The current frame is transmitting; these four bytes should fill the FIFO.
   enqueue_tx_byte(8'h11);
   enqueue_tx_byte(8'h22);
   enqueue_tx_byte(8'h33);
   enqueue_tx_byte(8'h44);

   if (tx_fifo_full !== 1'b1) begin
       $display("FAIL: TX FIFO should be full after four queued bytes");
       $finish;
   end
   $display("PASS: TX FIFO reached full");

   // Attempt one more write while full; the FIFO should ignore it.
   @(negedge clk);
   tx_wr_data = 8'h55;
   tx_wr_en   = 1'b1;
   @(negedge clk);
   tx_wr_en   = 1'b0;

   if (tx_fifo_full !== 1'b1) begin
       $display("FAIL: TX FIFO changed state after a write while full");
       $finish;
   end

   // Read each received byte as it arrives, checking order and that 55 was dropped.
   read_rx_byte(8'hA0);
   read_rx_byte(8'h11);
   read_rx_byte(8'h22);
   read_rx_byte(8'h33);
   read_rx_byte(8'h44);

   wait (tx_fifo_empty === 1'b1);
   $display("PASS: TX FIFO preserved queued bytes and ignored the extra write");

   //Reset During Transmission
   // The TX FIFO can become empty before the final frame has finished.
   wait (tx_busy === 1'b0);

   // Begin a frame and reset while it is active.
   enqueue_tx_byte(8'hC3);
   wait (tx_busy === 1'b1);
   repeat (3) @(negedge clk);

   reset = 1'b1;
   #1;

   if ((tx_busy       !== 1'b0) ||
       (tx             !== 1'b1) ||
       (tx_fifo_empty  !== 1'b1) ||
       (rx_fifo_empty  !== 1'b1) ||
       (rx_rd_valid    !== 1'b0) ||
       (parity_error   !== 1'b0) ||
       (framing_error  !== 1'b0) ||
       (rx_overflow    !== 1'b0)) begin
       $display("FAIL: UART_SYSTEM did not clear correctly on reset");
       $display("tx_busy=%b tx=%b tx_empty=%b rx_empty=%b rx_valid=%b",
                tx_busy, tx, tx_fifo_empty, rx_fifo_empty, rx_rd_valid);
       $finish;
   end

   $display("PASS: Reset stopped TX and cleared the system");

   // Release reset and verify a fresh frame works afterward.
   @(negedge clk);
   reset = 1'b0;

   enqueue_tx_byte(8'hD6);
   read_rx_byte(8'hD6);
   wait (tx_busy === 1'b0);

   if ((tx_fifo_empty !== 1'b1) || (rx_fifo_empty !== 1'b1)) begin
       $display("FAIL: System did not return to an empty state after reset");
       $finish;
   end

   $display("PASS: UART_SYSTEM recovered and transferred data after reset");

   $finish;

end

initial begin
    #20000000;
    $display("FAIL: UART_SYSTEM testbench timeout");
    $finish;
end

always @(posedge clk or posedge reset) begin
    if (reset)
        saw_rx_overflow <= 1'b0;
    else if (rx_overflow)
        saw_rx_overflow <= 1'b1;
end

initial begin
    $dumpfile("UART_SYSTEM.vcd");
    $dumpvars(1, UART_SYSTEM_tb);
end

endmodule
