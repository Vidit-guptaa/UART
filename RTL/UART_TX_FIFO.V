`timescale 1ns/1ps

module UART_TX_FIFO #(
    parameter CLK_FREQ   = 50000000,
    parameter BAUD_RATE  = 9600,
    parameter FIFO_DEPTH = 16
) (
    input  wire       clk,
    input  wire       reset,

    input  wire       tx_wr_en,
    input  wire [7:0] tx_wr_data,

    output wire       tx,
    output wire       tx_busy,
    output wire       tx_fifo_full,
    output wire       tx_fifo_empty
);

    // FIFO-to-controller signals
    wire [7:0] fifo_rd_data;
    wire fifo_rd_valid;
    wire fifo_full;
    wire fifo_empty;
    reg  fifo_rd_en;

    // Controller-to-transmitter signals
    reg  [7:0] tx_data;
    reg        tx_start;
    wire       tx_serial;
    wire       tx_core_busy;

    // Controller state declarations
    localparam [1:0] C_IDLE          = 2'd0,
                     C_WAIT_FIFO     = 2'd1,
                     C_WAIT_TX_START = 2'd2,
                     C_WAIT_TX_DONE  = 2'd3;

    reg [1:0] ctrl_state;

    assign tx            = tx_serial;
    assign tx_busy       = tx_core_busy;
    assign tx_fifo_full  = fifo_full;
    assign tx_fifo_empty = fifo_empty;

    Sync_FIFO #(
        .DATA_WIDTH(8),
        .DEPTH(FIFO_DEPTH)
    ) tx_fifo (
        .clk      (clk),
        .reset    (reset),
        .wr_en    (tx_wr_en),
        .wr_data  (tx_wr_data),
        .rd_en    (fifo_rd_en),
        .rd_data  (fifo_rd_data),
        .rd_valid (fifo_rd_valid),
        .full     (fifo_full),
        .empty    (fifo_empty)
    );

    UART_tx #(
        .CLK_FREQ(CLK_FREQ),
        .BAUD_RATE(BAUD_RATE)
    ) tx_core (
        .clk     (clk),
        .reset   (reset),
        .start   (tx_start),
        .data_in (tx_data),
        .tx      (tx_serial),
        .busy    (tx_core_busy)
    );

    //Controller FSM
    always @(posedge clk or posedge reset) begin
        if (reset) begin
            ctrl_state <= C_IDLE;
            fifo_rd_en <= 1'b0;
            tx_start   <= 1'b0;
            tx_data    <= 8'b0;
        end else begin
            // Both requests are one-clock pulses
            fifo_rd_en <= 1'b0;
            tx_start   <= 1'b0;

            case (ctrl_state)
                C_IDLE: begin
                    if (!fifo_empty && !tx_core_busy) begin
                        fifo_rd_en <= 1'b1;
                        ctrl_state <= C_WAIT_FIFO;
                    end
                end

                C_WAIT_FIFO: begin
                    if (fifo_rd_valid) begin
                        tx_data    <= fifo_rd_data;
                        tx_start   <= 1'b1;
                        ctrl_state <= C_WAIT_TX_START;
                    end
                end

                C_WAIT_TX_START: begin
                    if (tx_core_busy)
                        ctrl_state <= C_WAIT_TX_DONE;
                end

                C_WAIT_TX_DONE: begin
                    if (!tx_core_busy)
                        ctrl_state <= C_IDLE;
                end

                default: begin
                    ctrl_state <= C_IDLE;
                end
            endcase
        end
    end



endmodule
