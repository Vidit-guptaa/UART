`timescale 1ns/1ps

module UART_tx #(
    parameter CLK_FREQ = 50000000,
    parameter BAUD_RATE = 9600
) (
    input  wire       clk,
    input  wire       reset,
    input  wire       start,
    input  wire [7:0] data_in,

    output reg        tx,
    output reg        busy
);

    // Number of 50 MHz clocks in one transmitted bit
    localparam CLKS_PER_BIT = CLK_FREQ / BAUD_RATE;

    // Width needed for a counter that counts from 0 to CLKS_PER_BIT - 1
    localparam CLK_COUNT_WIDTH =
        (CLKS_PER_BIT <= 1) ? 1 : $clog2(CLKS_PER_BIT);

    // Transmitter states
    localparam [2:0] S_IDLE   = 3'd0,
                     S_START  = 3'd1,
                     S_DATA   = 3'd2,
                     S_PARITY = 3'd3,
                     S_STOP   = 3'd4;

    reg [2:0] state;
    reg [CLK_COUNT_WIDTH-1:0] clk_count;
    reg [2:0] bit_count;
    reg [7:0] shift_reg;
    reg parity_bit;

    always @(posedge clk or posedge reset) begin
        if (reset) begin
            state      <= S_IDLE;
            clk_count  <= 0;
            bit_count  <= 0;
            shift_reg  <= 0;
            parity_bit <= 0;
            tx         <= 1'b1;
            busy       <= 1'b0;
        end else begin
            case (state)

                S_IDLE: begin
                    tx        <= 1'b1;
                    busy      <= 1'b0;
                    clk_count <= 0;
                    bit_count <= 0;

                    if (start) begin
                        shift_reg  <= data_in;
                        parity_bit <= ^data_in;
                        tx         <= 1'b0;
                        busy       <= 1'b1;
                        state      <= S_START;
                    end
                end

                S_START: begin
                    if (clk_count == CLKS_PER_BIT - 1) begin
                        clk_count <= 0;
                        tx        <= shift_reg[0];
                        shift_reg <= {1'b0, shift_reg[7:1]};
                        bit_count <= 0;
                        state     <= S_DATA;
                    end else begin
                        clk_count <= clk_count + 1'b1;
                    end
                end

                S_DATA: begin
                    if (clk_count == CLKS_PER_BIT - 1) begin
                        clk_count <= 0;

                        if (bit_count == 3'd7) begin
                            tx    <= parity_bit;
                            state <= S_PARITY;
                        end else begin
                            tx        <= shift_reg[0];
                            shift_reg <= {1'b0, shift_reg[7:1]};
                            bit_count <= bit_count + 1'b1;
                        end
                    end else begin
                        clk_count <= clk_count + 1'b1;
                    end
                end

                S_PARITY: begin
                    if (clk_count == CLKS_PER_BIT - 1) begin
                        clk_count <= 0;
                        tx        <= 1'b1;
                        state     <= S_STOP;
                    end else begin
                        clk_count <= clk_count + 1'b1;
                    end
                end

                S_STOP: begin
                    if (clk_count == CLKS_PER_BIT - 1) begin
                        clk_count <= 0;
                        tx        <= 1'b1;
                        busy      <= 1'b0;
                        state     <= S_IDLE;
                    end else begin
                        clk_count <= clk_count + 1'b1;
                    end
                end

                default: begin
                    state      <= S_IDLE;
                    clk_count  <= 0;
                    bit_count  <= 0;
                    tx         <= 1'b1;
                    busy       <= 1'b0;
                end

            endcase
        end
    end



endmodule
