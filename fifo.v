`timescale 1ns / 1ps
module sync_fifo (
    input  wire        clk,
    input  wire        reset,
    input  wire        FIFO_WR_EN,
    input  wire        FIFO_RD_EN,
    input  wire [31:0] write_data,
    output wire [31:0] read_data,  
    output wire        FIFO_FULL,
    output wire        FIFO_EMPTY
);
    localparam DEPTH      = 16;
    localparam ADDR_WIDTH = 4;
    localparam PTR_WIDTH  = ADDR_WIDTH + 1;

    reg [31:0]          mem [0:DEPTH-1];
    reg [PTR_WIDTH-1:0] wr_ptr;
    reg [PTR_WIDTH-1:0] rd_ptr;

    wire [ADDR_WIDTH-1:0] wr_addr = wr_ptr[ADDR_WIDTH-1:0];
    wire [ADDR_WIDTH-1:0] rd_addr = rd_ptr[ADDR_WIDTH-1:0];

    assign FIFO_EMPTY = (wr_ptr == rd_ptr);
    assign FIFO_FULL  = (wr_addr == rd_addr) &&
                        (wr_ptr[PTR_WIDTH-1] != rd_ptr[PTR_WIDTH-1]);

    assign read_data = mem[rd_addr];

// Write / Read Pointers Update
    always @(posedge clk or posedge reset) begin
        if (reset) begin
            wr_ptr <= {PTR_WIDTH{1'b0}};
            rd_ptr <= {PTR_WIDTH{1'b0}};
        end else begin
            if (FIFO_WR_EN && !FIFO_FULL) begin
                mem[wr_addr] <= write_data;
                wr_ptr       <= wr_ptr + 1'b1;
            end
            
            if (FIFO_RD_EN && !FIFO_EMPTY) begin
                rd_ptr       <= rd_ptr + 1'b1;
            end
        end
    end

endmodule