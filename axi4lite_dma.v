`timescale 1ns / 1ps
module axi4lite_dma (
    input  wire        clk,
    input  wire        reset,
    input  wire        trigger,
    input  wire [4:0]  length,           
    input  wire [31:0] source_address,
    input  wire [31:0] destination_add,
    // AXI4-Lite Read address channel
    input  wire        ARREADY,
    output reg  [31:0] ARADDR,
    output reg         ARVALID,
    // AXI4-Lite Read data channel
    input  wire [31:0] RDATA,
    input  wire        RVALID,
    output reg         RREADY,
    // AXI4-Lite Write address channel
    input  wire        AWREADY,
    output reg  [31:0] AWADDR,
    output reg         AWVALID,
    // AXI4-Lite Write data channel
    input  wire        WREADY,
    output reg  [31:0] WDATA,
    output reg         WVALID,
    // AXI4-Lite Write response channel
    input  wire        BVALID,
    output reg         BREADY,
    // Status
    output reg         done
);

    // Read FSM
    localparam RD_IDLE = 2'd0;
    localparam RD_INIT = 2'd1;
    localparam RD_WAIT = 2'd2;
    localparam RD_DATA = 2'd3;

    // Write FSM
    localparam WR_IDLE      = 3'd0;
    localparam WR_WAIT_FIFO = 3'd1;   
    localparam WR_SETUP     = 3'd2;   
    localparam WR_HANDSHAKE = 3'd3; 
    localparam WR_RESP      = 3'd4;   


    reg [1:0]  rd_state;
    reg [2:0]  wr_state;

    reg [4:0]  rd_count;             //so word da doc
    reg [4:0]  wr_count;             //so word da ghi
    reg [31:0] rd_addr;              // read address hien tai
    reg [31:0] wr_addr;              // write address hien tai

    reg        aw_done;              // AW handshake hoàn thành trong lần ghi hiện tại
    reg        w_done;               // W  handshake hoàn thành trong lần ghi hiện tại

    wire [4:0] word_count;           //tong so word can truyen
    assign word_count = {2'b00, length[4:2]};  // length / 4

//FIFO
    reg        fifo_wen, fifo_ren;
    reg [31:0] fifo_wdata;
    wire [31:0] fifo_rdata;
    wire       fifo_full, fifo_empty;

    sync_fifo fifo (
        .clk        (clk),
        .reset      (reset),
        .FIFO_WR_EN (fifo_wen),
        .FIFO_RD_EN (fifo_ren),
        .write_data (fifo_wdata),
        .read_data  (fifo_rdata),
        .FIFO_FULL  (fifo_full),
        .FIFO_EMPTY (fifo_empty)
    );

// Done logic
    wire rd_done = (rd_count == word_count) && (word_count != 0);
    wire wr_done = (wr_count == word_count) && (word_count != 0);

    always @(posedge clk or posedge reset) begin
        if (reset)
            done <= 1'b0;
        else if (trigger)
            done <= 1'b0;          
        else if (rd_done && wr_done)
            done <= 1'b1;          
    end

// Read FSM
    always @(posedge clk or posedge reset) begin
        if (reset) begin
            rd_state  <= RD_IDLE;
            rd_count  <= 5'd0;
            rd_addr   <= 32'd0;
            ARADDR    <= 32'd0;
            ARVALID   <= 1'b0;
            RREADY    <= 1'b1;     
            fifo_wen  <= 1'b0;
            fifo_wdata <= 32'd0;
        end else begin
            fifo_wen <= 1'b0;

            case (rd_state)
                RD_IDLE: begin
                    ARVALID <= 1'b0;
                    ARADDR  <= 32'd0;
                    if (trigger) begin
                        rd_count <= 5'd0;
                        rd_addr  <= source_address;
                        rd_state <= RD_INIT;
                    end
                end

                RD_INIT: begin
                    if (rd_count == word_count) begin
                        rd_state <= RD_IDLE;
                    end else if (!fifo_full) begin
                        ARADDR   <= rd_addr;
                        ARVALID  <= 1'b1;
                        rd_state <= RD_WAIT;
                    end
                end

                RD_WAIT: begin
                    if (ARVALID && ARREADY) begin
                        ARVALID  <= 1'b0;
                        rd_state <= RD_DATA;
                    end
                end

                RD_DATA: begin
                    if (RVALID && RREADY) begin
                        fifo_wen   <= 1'b1;
                        fifo_wdata <= RDATA;
                        rd_count   <= rd_count + 5'd1;
                        rd_addr    <= rd_addr + 32'd4;
                        rd_state   <= RD_INIT;
                    end
                end

                default: rd_state <= RD_IDLE;
            endcase
        end
    end

// Write FSM
    always @(posedge clk or posedge reset) begin
        if (reset) begin
            wr_state  <= WR_IDLE;
            wr_count  <= 5'd0;
            wr_addr   <= 32'd0;
            AWADDR    <= 32'd0;
            AWVALID   <= 1'b0;
            WDATA     <= 32'd0;
            WVALID    <= 1'b0;
            BREADY    <= 1'b1;     
            fifo_ren  <= 1'b0;
            aw_done   <= 1'b0;
            w_done    <= 1'b0;
        end else begin
            fifo_ren <= 1'b0;

            case (wr_state)
                WR_IDLE: begin
                    AWVALID  <= 1'b0;
                    WVALID   <= 1'b0;
                    if (trigger) begin
                        wr_count <= 5'd0;
                        wr_addr  <= destination_add;
                        wr_state <= WR_WAIT_FIFO;
                    end
                end

                WR_WAIT_FIFO: begin
                    if (wr_count == word_count) begin
                        wr_state <= WR_IDLE;
                    end else if (!fifo_empty) begin
                        fifo_ren <= 1'b1;
                        wr_state <= WR_SETUP;
                    end
                end

                WR_SETUP: begin
                    AWADDR   <= wr_addr;
                    AWVALID  <= 1'b1;
                    WDATA    <= fifo_rdata;   
                    WVALID   <= 1'b1;
                    aw_done  <= 1'b0;
                    w_done   <= 1'b0;
                    wr_state <= WR_HANDSHAKE;
                end

                WR_HANDSHAKE: begin
                    if (AWVALID && AWREADY) begin
                        AWVALID <= 1'b0;
                        aw_done <= 1'b1;
                    end
                    if (WVALID && WREADY) begin
                        WVALID <= 1'b0;
                        w_done <= 1'b1;
                    end
                    if ((aw_done || (AWVALID && AWREADY)) &&
                        (w_done  || (WVALID  && WREADY))) begin
                        wr_state <= WR_RESP;
                    end
                end

                WR_RESP: begin
                    if (BVALID && BREADY) begin
                        wr_count <= wr_count + 5'd1;
                        wr_addr  <= wr_addr + 32'd4;
                        wr_state <= WR_WAIT_FIFO;
                    end
                end

                default: wr_state <= WR_IDLE;
            endcase
        end
    end

endmodule