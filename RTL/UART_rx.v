`timescale 1ns/1ps

module UART_rx #(
    parameter CLK_FREQ   = 50000000,
    parameter BAUD_RATE  = 9600,
    parameter OVERSAMPLE = 16
) (
    input  wire       clk,
    input  wire       reset,
    input  wire       rx,

    output reg  [7:0] data_out,
    output reg        data_valid,
    output reg        parity_error,
    output reg        framing_error
);

    // System-clock cycles between 16x sampling ticks
    localparam CLKS_PER_SAMPLE =
        CLK_FREQ / (BAUD_RATE * OVERSAMPLE);

    localparam DIV_COUNT_WIDTH =
        (CLKS_PER_SAMPLE <= 1) ? 1 : $clog2(CLKS_PER_SAMPLE);

    localparam SAMPLE_COUNT_WIDTH =
        (OVERSAMPLE <= 1) ? 1 : $clog2(OVERSAMPLE);

    // Receiver states
    localparam [2:0] S_WAIT_HIGH  = 3'd0,
                     S_IDLE       = 3'd1,
                     S_START_CHECK = 3'd2,
                     S_DATA       = 3'd3,
                     S_PARITY     = 3'd4,
                     S_STOP       = 3'd5;

    reg [2:0] state;

    // Synchronizer and falling-edge history
    reg rx_meta;
    reg rx_sync;
    reg rx_prev;

    // Timing and bit storage
    reg [DIV_COUNT_WIDTH-1:0] sample_div_count;
    reg [SAMPLE_COUNT_WIDTH-1:0] sample_count;
    reg [2:0] bit_count;
    reg [7:0] shift_reg;
    reg parity_bad;

    wire sample_tick;
    assign sample_tick =
        (sample_div_count == CLKS_PER_SAMPLE - 1);

    //Two-flop RX Synchronizer
    always @(posedge clk or posedge reset) begin
        if (reset) begin
            rx_meta <= 1'b1;
            rx_sync <= 1'b1;
        end else begin
            rx_meta <= rx;
            rx_sync <= rx_meta;
        end
    end

    //Control State block
    wire start_fall;
    assign start_fall = rx_prev && !rx_sync;

    always @(posedge clk or posedge reset) begin
        if (reset) begin
            state           <= S_WAIT_HIGH;
            rx_prev         <= 1'b1;
            sample_div_count <= 0;
            sample_count    <= 0;
            bit_count       <= 0;
            shift_reg       <= 0;
            parity_bad      <= 0;

            data_out        <= 0;
            data_valid      <= 1'b0;
            parity_error    <= 1'b0;
            framing_error   <= 1'b0;
        end else begin
            // Remember the synchronized RX value from this clock
            rx_prev <= rx_sync;

            // Status outputs are pulses; cleared, unless a state asserts one
            data_valid    <= 1'b0;
            parity_error  <= 1'b0;
            framing_error <= 1'b0;

            // Generate one sampling tick every CLKS_PER_SAMPLE clocks
            if ((state != S_WAIT_HIGH) && (state != S_IDLE)) begin
                if (sample_tick)
                    sample_div_count <= 0;
                else
                    sample_div_count <= sample_div_count + 1'b1;
            end

            case (state)
                S_WAIT_HIGH: begin
                    sample_div_count <= 0;
                    sample_count     <= 0;

                    if (rx_sync)
                        state <= S_IDLE;
                end

                S_IDLE: begin
                    sample_div_count <= 0;
                    sample_count     <= 0;

                    if (start_fall) begin
                        state       <= S_START_CHECK;
                        sample_count <= 0;
                        parity_bad <= 1'b0;
                    end
                end

                S_START_CHECK: begin
                    if (sample_tick) begin
                        if (sample_count == (OVERSAMPLE / 2) - 1) begin
                            sample_count <= 0;

                            if (rx_sync == 1'b0) begin
                                // Start bit is still low at its center
                                bit_count <= 0;
                                state     <= S_DATA;
                            end else begin
                                // Likely a short glitch, not a real frame
                                state <= S_WAIT_HIGH;
                            end
                        end else begin
                            sample_count <= sample_count + 1'b1;
                        end
                    end
                end

                S_DATA: begin
                    if (sample_tick) begin
                        if (sample_count == OVERSAMPLE - 1) begin
                            sample_count <= 0;

                            // RX sends d0 first, so shift each sample right
                            shift_reg <= {rx_sync, shift_reg[7:1]};

                            if (bit_count == 3'd7) begin
                                state <= S_PARITY;
                            end else begin
                                bit_count <= bit_count + 1'b1;
                            end
                        end else begin
                            sample_count <= sample_count + 1'b1;
                        end
                    end
                end

                S_PARITY: begin
                    if (sample_tick) begin
                        if (sample_count == OVERSAMPLE - 1) begin
                            sample_count <= 0;

                            // For even parity, expected parity is XOR of data
                            parity_bad <= rx_sync ^ (^shift_reg);
                            state      <= S_STOP;
                        end else begin
                            sample_count <= sample_count + 1'b1;
                        end
                    end
                end

                S_STOP: begin
                    if (sample_tick) begin
                        if (sample_count == OVERSAMPLE - 1) begin
                            sample_count <= 0;
                            state        <= S_WAIT_HIGH;

                            // Report parity mismatch at frame completion
                            if (parity_bad)
                                parity_error <= 1'b1;

                            if (rx_sync == 1'b1) begin
                                data_out   <= shift_reg;
                                data_valid <= 1'b1;
                            end else begin
                                framing_error <= 1'b1;
                            end
                        end else begin
                            sample_count <= sample_count + 1'b1;
                        end
                    end
                end

                default: begin
                    state <= state;
                end
            endcase
        end
    end

endmodule
