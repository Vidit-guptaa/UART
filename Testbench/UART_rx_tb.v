`timescale 1ns/1ps

module UART_rx_tb;

    localparam CLK_FREQ   = 50000000;
    localparam BAUD_RATE  = 9600;
    localparam OVERSAMPLE = 16;
    localparam CLKS_PER_BIT = CLK_FREQ / BAUD_RATE;

    reg clk;
    reg reset;
    reg rx;

    wire [7:0] data_out;
    wire data_valid;
    wire parity_error;
    wire framing_error;

    UART_rx #(
        .CLK_FREQ(CLK_FREQ),
        .BAUD_RATE(BAUD_RATE),
        .OVERSAMPLE(OVERSAMPLE)
    ) dut (
        .clk           (clk),
        .reset         (reset),
        .rx            (rx),
        .data_out      (data_out),
        .data_valid    (data_valid),
        .parity_error  (parity_error),
        .framing_error (framing_error)
    );

    initial begin
        clk = 0;
        forever #10 clk = ~clk;
    end

    initial begin
        reset = 1;
        rx    = 1'b1;

        #40;
        reset = 0;
    end

    //UART frame sending
    task send_uart_frame;
        input [7:0] payload;
        input corrupt_parity;
        integer bit_index;
        input corrupt_stop;

        begin
            // Start bit
            @(negedge clk);
            rx = 1'b0;
            repeat (CLKS_PER_BIT) @(negedge clk);

            // Eight data bits, least significant bit first
            for (bit_index = 0; bit_index < 8; bit_index = bit_index + 1) begin
                rx = payload[bit_index];
                repeat (CLKS_PER_BIT) @(negedge clk);
            end

            // Even parity; corrupt_parity=1 flips it for an error test
            rx = (^payload) ^ corrupt_parity;
            repeat (CLKS_PER_BIT) @(negedge clk);

            // Stop bit; drive low when testing a framing error
            rx = !corrupt_stop;
            repeat (CLKS_PER_BIT) @(negedge clk);

            // Return to idle high and give the receiver time to re-arm
            rx = 1'b1;
            repeat (4) @(negedge clk);
        end
    endtask

    //Check the frame to be good
    task test_receive_good_frame;
        input [7:0] expected_data;
        begin
            fork
                begin
                    send_uart_frame(expected_data, 1'b0, 1'b0);
                end

                begin
                    // Watch while the driver is sending; data_valid is a pulse
                    wait (data_valid || parity_error || framing_error);

                    if ((data_valid !== 1'b1) ||
                        (data_out !== expected_data) ||
                        (parity_error !== 1'b0) ||
                        (framing_error !== 1'b0)) begin
                        $display("FAIL: Good frame was not received correctly");
                        $display("Expected=%h Got=%h valid=%b parity_error=%b framing_error=%b",
                                 expected_data, data_out, data_valid,
                                 parity_error, framing_error);
                        $finish;
                    end else begin
                        $display("PASS: test_receive_good_frame data=%h",
                                 expected_data);
                    end
                end
            join
        end
    endtask

    //Bad Parity Received
    task test_receive_bad_parity;
        input [7:0] test_data;
        begin
            fork
                begin
                    // Flip the correct even-parity bit
                    send_uart_frame(test_data, 1'b1, 1'b0);
                end

                begin
                    wait (data_valid || parity_error || framing_error);

                    if ((data_valid !== 1'b1) ||
                        (data_out !== test_data) ||
                        (parity_error !== 1'b1) ||
                        (framing_error !== 1'b0)) begin
                        $display("FAIL: Bad-parity frame status was incorrect");
                        $display("Expected data=%h Got=%h valid=%b parity_error=%b framing_error=%b",
                                 test_data, data_out, data_valid,
                                 parity_error, framing_error);
                        $finish;
                    end else begin
                        $display("PASS: test_receive_bad_parity data=%h",
                                 test_data);
                    end
                end
            join
        end
    endtask

    //Stop bit error
    task test_receive_bad_stop;
        input [7:0] test_data;
        reg [7:0] previous_data;
        begin
            previous_data = data_out;

            fork
                begin
                    send_uart_frame(test_data, 1'b0, 1'b1);
                end

                begin
                    wait (data_valid || parity_error || framing_error);

                    if ((data_valid !== 1'b0) ||
                        (parity_error !== 1'b0) ||
                        (framing_error !== 1'b1) ||
                        (data_out !== previous_data)) begin
                        $display("FAIL: Bad-stop frame status was incorrect");
                        $display("data_out=%h valid=%b parity_error=%b framing_error=%b",
                                 data_out, data_valid, parity_error,
                                 framing_error);
                        $finish;
                    end else begin
                        $display("PASS: test_receive_bad_stop");
                    end
                end
            join
        end
    endtask

    //False Start error
    task test_false_start;
        integer cycle_count;
        reg [7:0] previous_data;
        begin
            previous_data = data_out;

            fork
                begin
                    // Low for only one quarter of a bit, then return to idle
                    @(negedge clk);
                    rx = 1'b0;
                    repeat (CLKS_PER_BIT / 4) @(negedge clk);
                    rx = 1'b1;
                end

                begin
                    // Watch a full-frame window for any false status pulse
                    for (cycle_count = 0;
                         cycle_count < 12 * CLKS_PER_BIT;
                         cycle_count = cycle_count + 1) begin
                        @(posedge clk);

                        if ((data_valid !== 1'b0) ||
                            (parity_error !== 1'b0) ||
                            (framing_error !== 1'b0)) begin
                            $display("FAIL: False start produced a status pulse");
                            $finish;
                        end
                    end

                    if (data_out !== previous_data) begin
                        $display("FAIL: False start changed data_out");
                        $finish;
                    end else begin
                        $display("PASS: test_false_start");
                    end
                end
            join
        end
    endtask

    initial begin
        @(negedge reset);
        @(posedge clk);
        @(negedge clk);

        test_receive_good_frame(8'h53);
        test_receive_bad_parity(8'hA5);
        test_receive_bad_stop(8'h3C);
        test_false_start();
        test_receive_good_frame(8'hC3);

        $finish;
    end

    initial begin
        #6500000;
        $display("FAIL: Testbench timeout");
        $finish;
    end



endmodule
