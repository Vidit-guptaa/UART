`timescale 1ns/1ps

module UART_SYSTEM #(
    parameter CLK_FREQ       = 50000000,
    parameter BAUD_RATE      = 9600,
    parameter OVERSAMPLE     = 16,
    parameter TX_FIFO_DEPTH  = 16,
    parameter RX_FIFO_DEPTH  = 16
) (
    input  wire       clk,
    input  wire       reset,

    input  wire       tx_wr_en,
    input  wire [7:0] tx_wr_data,
    output wire       tx,
    output wire       tx_busy,
    output wire       tx_fifo_full,
    output wire       tx_fifo_empty,

    input  wire       rx,
    input  wire       rx_rd_en,
    output wire [7:0] rx_rd_data,
    output wire       rx_rd_valid,
    output wire       rx_fifo_full,
    output wire       rx_fifo_empty,
    output wire       parity_error,
    output wire       framing_error,
    output wire       rx_overflow
);

    UART_TX_FIFO #(
        .CLK_FREQ(CLK_FREQ),
        .BAUD_RATE(BAUD_RATE),
        .FIFO_DEPTH(TX_FIFO_DEPTH)
    ) tx_channel (
        .clk           (clk),
        .reset         (reset),
        .tx_wr_en      (tx_wr_en),
        .tx_wr_data    (tx_wr_data),
        .tx            (tx),
        .tx_busy       (tx_busy),
        .tx_fifo_full  (tx_fifo_full),
        .tx_fifo_empty (tx_fifo_empty)
    );

    UART_RX_FIFO #(
        .CLK_FREQ(CLK_FREQ),
        .BAUD_RATE(BAUD_RATE),
        .OVERSAMPLE(OVERSAMPLE),
        .FIFO_DEPTH(RX_FIFO_DEPTH)
    ) rx_channel (
        .clk           (clk),
        .reset         (reset),
        .rx            (rx),
        .rd_en         (rx_rd_en),
        .rd_data       (rx_rd_data),
        .rd_valid      (rx_rd_valid),
        .rx_fifo_full  (rx_fifo_full),
        .rx_fifo_empty (rx_fifo_empty),
        .parity_error  (parity_error),
        .framing_error (framing_error),
        .rx_overflow   (rx_overflow)
    );



endmodule
