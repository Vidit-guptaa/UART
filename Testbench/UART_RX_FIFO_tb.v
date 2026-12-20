`timescale 1ns/1ps

module UART_RX_FIFO_tb;

    localparam CLK_FREQ   = 50000000;
    localparam BAUD_RATE  = 9600;
    localparam OVERSAMPLE = 16;
    localparam CLKS_PER_BIT = CLK_FREQ / BAUD_RATE;
    localparam FIFO_DEPTH = 2;

    reg clk;
    reg reset;
    reg rx;
    reg rd_en;

    wire [7:0] rd_data;
    wire rd_valid;
    wire rx_fifo_full;
    wire rx_fifo_empty;
    wire parity_error;
    wire framing_error;
    wire rx_overflow;

    UART_RX_FIFO #(
        .CLK_FREQ(CLK_FREQ),
        .BAUD_RATE(BAUD_RATE),
        .OVERSAMPLE(OVERSAMPLE),
        .FIFO_DEPTH(FIFO_DEPTH)
    ) dut (
        .clk           (clk),
        .reset         (reset),
        .rx            (rx),
        .rd_en         (rd_en),
        .rd_data       (rd_data),
        .rd_valid      (rd_valid),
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
        reset = 1;
        rx    = 1'b1;
        rd_en = 1'b0;

        #40;
        reset = 0;
    end

    //Send a complete frame
    task send_uart_frame;
        input [7:0] payload;
        input corrupt_parity;
        input corrupt_stop;
        integer bit_index;
        begin
            // Start bit
            @(negedge clk);
            rx = 1'b0;
            repeat (CLKS_PER_BIT) @(negedge clk);

            // Data bits, LSB first
            for (bit_index = 0; bit_index < 8; bit_index = bit_index + 1) begin
                rx = payload[bit_index];
                repeat (CLKS_PER_BIT) @(negedge clk);
            end

            // Even parity, optionally inverted for an error test
            rx = (^payload) ^ corrupt_parity;
            repeat (CLKS_PER_BIT) @(negedge clk);

            // Stop bit; drive low to create a framing error
            rx = !corrupt_stop;
            repeat (CLKS_PER_BIT) @(negedge clk);

            // Return RX high and allow the receiver to re-arm
            rx = 1'b1;
            repeat (4) @(negedge clk);
        end
    endtask

    //Monitoring the byte
    task read_and_check_byte;
        input [7:0] expected_data;
        begin
            // Confirm a byte is available before requesting a read
            @(negedge clk);
            if (rx_fifo_empty !== 1'b0) begin
                $display("FAIL: RX FIFO is empty before expected read");
                $finish;
            end

            rd_en = 1'b1;

            // FIFO accepts the read on the intervening rising edge
            @(negedge clk);
            rd_en = 1'b0;

            if ((rd_valid !== 1'b1) ||
                (rd_data !== expected_data)) begin
                $display("FAIL: RX FIFO read mismatch");
                $display("Expected=%h Got=%h rd_valid=%b",
                         expected_data, rd_data, rd_valid);
                $finish;
            end else begin
                $display("PASS: read byte=%h", rd_data);
            end
        end
    endtask

    //Bad Parity bit reported 
    task test_bad_parity_frame;
        input [7:0] test_data;
        begin
            fork
                begin
                    send_uart_frame(test_data, 1'b1, 1'b0);
                end

                begin
                    // Watch for the receiver's one-clock error pulse
                    wait (parity_error || framing_error || rx_overflow);

                    if ((parity_error !== 1'b1) ||
                        (framing_error !== 1'b0) ||
                        (rx_overflow !== 1'b0)) begin
                        $display("FAIL: Bad-parity status was incorrect");
                        $finish;
                    end else begin
                        $display("PASS: test_bad_parity_frame");
                    end
                end
            join

            if (rx_fifo_empty !== 1'b1) begin
                $display("FAIL: Bad-parity byte was stored");
                $finish;
            end
        end
    endtask

    //Framing Error
    task test_bad_framing_frame;
        input [7:0] test_data;
        begin
            fork
                begin
                    send_uart_frame(test_data, 1'b0, 1'b1);
                end

                begin
                    wait (parity_error || framing_error || rx_overflow);

                    if ((parity_error !== 1'b0) ||
                        (framing_error !== 1'b1) ||
                        (rx_overflow !== 1'b0)) begin
                        $display("FAIL: Bad-stop status was incorrect");
                        $finish;
                    end else begin
                        $display("PASS: test_bad_framing_frame");
                    end
                end
            join

            if (rx_fifo_empty !== 1'b1) begin
                $display("FAIL: Bad-stop byte was stored");
                $finish;
            end
        end
    endtask

    //Overflow Checks
    task test_fifo_overflow;
        begin
            send_uart_frame(8'h11, 1'b0, 1'b0);
            if ((rx_fifo_empty !== 1'b0) ||
                (rx_fifo_full !== 1'b0)) begin
                $display("FAIL: FIFO status after first byte");
                $finish;
            end

            send_uart_frame(8'h22, 1'b0, 1'b0);
            if ((rx_fifo_empty !== 1'b0) ||
                (rx_fifo_full !== 1'b1)) begin
                $display("FAIL: FIFO did not become full after two bytes");
                $finish;
            end

            // Third good byte should be dropped and report overflow
            fork
                begin
                    send_uart_frame(8'h33, 1'b0, 1'b0);
                end

                begin
                    wait (rx_overflow === 1'b1);
                    $display("PASS: test_fifo_overflow pulse");
                end
            join

            if (rx_fifo_full !== 1'b1) begin
                $display("FAIL: Overflow changed the full FIFO status");
                $finish;
            end

            // The original two bytes should still be queued in order
            read_and_check_byte(8'h11);
            read_and_check_byte(8'h22);

            if (rx_fifo_empty !== 1'b1) begin
                $display("FAIL: FIFO should be empty after draining");
                $finish;
            end
        end
    endtask

    initial begin
        @(negedge reset);
        @(posedge clk);
        @(negedge clk);

        if ((rx_fifo_empty !== 1'b1) ||
            (rx_fifo_full !== 1'b0) ||
            (rx_overflow !== 1'b0)) begin
            $display("FAIL: RX FIFO reset status is incorrect");
            $finish;
        end

        send_uart_frame(8'h53, 1'b0, 1'b0);

        if (rx_fifo_empty !== 1'b0) begin
            $display("FAIL: Good frame was not stored in RX FIFO");
            $finish;
        end

        read_and_check_byte(8'h53);
        test_bad_parity_frame(8'hA5);
        test_bad_framing_frame(8'h3C);
        test_fifo_overflow();

        if (rx_fifo_empty !== 1'b1) begin
            $display("FAIL: RX FIFO should be empty after the read");
            $finish;
        end

        $display("PASS: test_rx_fifo_normal");
        $finish;
    end

    initial begin
        #8000000;
        $display("FAIL: RX FIFO testbench timeout");
        $finish;
    end



endmodule
