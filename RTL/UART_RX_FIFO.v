`timescale 1ns/1ps

module UART_RX_FIFO #(
    parameter CLK_FREQ    = 50000000,
    parameter BAUD_RATE   = 9600,
    parameter OVERSAMPLE  = 16,
    parameter FIFO_DEPTH  = 16
) (
    input  wire       clk,
    input  wire       reset,
    input  wire       rx,

    input  wire       rd_en,
    output wire [7:0] rd_data,
    output wire       rd_valid,

    output wire       rx_fifo_full,
    output wire       rx_fifo_empty,
    output wire       parity_error,
    output wire       framing_error,
    output reg        rx_overflow
);

    // UART receiver outputs
    wire [7:0] uart_data;
    wire uart_valid;
    wire uart_parity_error;
    wire uart_framing_error;

    // FIFO status and write control
    wire fifo_full;
    wire fifo_empty;
    wire fifo_wr_en;

    assign rx_fifo_full  = fifo_full;
    assign rx_fifo_empty = fifo_empty;
    assign parity_error  = uart_parity_error;
    assign framing_error = uart_framing_error;

    // Store only complete frames with correct parity, and only if space exists
    assign fifo_wr_en =
        uart_valid && !uart_parity_error && !fifo_full;

    UART_rx #(
        .CLK_FREQ(CLK_FREQ),
        .BAUD_RATE(BAUD_RATE),
        .OVERSAMPLE(OVERSAMPLE)
    ) rx_receiver (
        .clk           (clk),
        .reset         (reset),
        .rx            (rx),
        .data_out      (uart_data),
        .data_valid    (uart_valid),
        .parity_error  (uart_parity_error),
        .framing_error (uart_framing_error)
    );

    Sync_FIFO #(
        .DATA_WIDTH(8),
        .DEPTH(FIFO_DEPTH)
    ) rx_fifo (
        .clk      (clk),
        .reset    (reset),
        .wr_en    (fifo_wr_en),
        .wr_data  (uart_data),
        .rd_en    (rd_en),
        .rd_data  (rd_data),
        .rd_valid (rd_valid),
        .full     (fifo_full),
        .empty    (fifo_empty)
    );

    always @(posedge clk or posedge reset) begin
        if (reset) begin
            rx_overflow <= 1'b0;
        end else begin
            // Clear by default so overflow is a one-clock pulse
            rx_overflow <= 1'b0;

            if (uart_valid && !uart_parity_error && fifo_full)
                rx_overflow <= 1'b1;
        end
    end

endmodule
