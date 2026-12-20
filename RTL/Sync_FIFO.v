`timescale 1ns/1ps
module Sync_FIFO #(
    parameter DATA_WIDTH = 8,
    parameter DEPTH      = 16
) (
    input  wire                  clk,
    input  wire                  reset,

    input  wire                  wr_en,
    input  wire [DATA_WIDTH-1:0] wr_data,

    input  wire                  rd_en,
    output reg  [DATA_WIDTH-1:0] rd_data,
    output reg                   rd_valid,

    output wire                  full,
    output wire                  empty
);

    wire do_write;
    wire do_read;

    // Storage for DEPTH words, each DATA_WIDTH bits wide
    reg [DATA_WIDTH-1:0] mem [0:DEPTH-1];

    // Read/write pointers address entries in the storage array
    localparam PTR_WIDTH =
        (DEPTH <= 2) ? 1 : $clog2(DEPTH);

    reg [PTR_WIDTH-1:0] wr_ptr;
    reg [PTR_WIDTH-1:0] rd_ptr;

    // Count must represent every occupancy from 0 through DEPTH
    localparam COUNT_WIDTH =
        (DEPTH < 2) ? 1 : $clog2(DEPTH + 1);

    reg [COUNT_WIDTH-1:0] count;

    assign empty = (count == 0);
    assign full  = (count == DEPTH);

assign do_write = wr_en && !full;
assign do_read  = rd_en && !empty;

//Advance Data and Read-Write Pointers
    always @(posedge clk or posedge reset) begin
        if (reset) begin
            wr_ptr   <= 0;
            rd_ptr   <= 0;
            rd_data  <= 0;
            rd_valid <= 0;
        end else begin
            rd_valid <= 0;              // Default: rd_valid is a one-clock pulse      
            if (do_write) begin
                mem[wr_ptr] <= wr_data;

                if (wr_ptr == DEPTH - 1)
                    wr_ptr <= 0;
                else
                    wr_ptr <= wr_ptr + 1'b1;
            end

            if (do_read) begin
                rd_data  <= mem[rd_ptr];
                rd_valid <= 1;

                if (rd_ptr == DEPTH - 1)
                    rd_ptr <= 0;
                else
                    rd_ptr <= rd_ptr + 1'b1;
            end
        end
    end

    //Count Increment 
    always @(posedge clk or posedge reset) begin
        if (reset) begin
            count <= 0;
        end else begin
            case ({do_write, do_read})
                2'b10: count <= count + 1'b1; // write only
                2'b01: count <= count - 1'b1; // read only
                default: count <= count;      // both or neither
            endcase
        end
    end

endmodule
