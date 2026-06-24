`timescale 1ns / 1ps

module tb_axi4lite_dma;

    // -------------------------------------------------------------------------
    // 1. Khai báo tín hi?u
    // -------------------------------------------------------------------------
    reg         clk;
    reg         reset;
    
    // DMA Control Signals
    reg         trigger;
    reg  [4:0]  length;
    reg  [31:0] source_address;
    reg  [31:0] destination_add;
    wire        done;
    
    // AXI4-Lite Read Channel
    reg         ARREADY;
    wire [31:0] ARADDR;
    wire        ARVALID;
    reg  [31:0] RDATA;
    reg         RVALID;
    wire        RREADY;
    
    // AXI4-Lite Write Channel
    reg         AWREADY;
    wire [31:0] AWADDR;
    wire        AWVALID;
    reg         WREADY;
    wire [31:0] WDATA;
    wire        WVALID;
    reg         BVALID;
    wire        BREADY;

    // -------------------------------------------------------------------------
    // 2. Kh?i t?o DUT (Device Under Test)
    // -------------------------------------------------------------------------
    axi4lite_dma dut (
        .clk(clk),
        .reset(reset),
        .trigger(trigger),
        .length(length),
        .source_address(source_address),
        .destination_add(destination_add),
        
        .ARREADY(ARREADY), .ARADDR(ARADDR), .ARVALID(ARVALID),
        .RDATA(RDATA), .RVALID(RVALID), .RREADY(RREADY),
        
        .AWREADY(AWREADY), .AWADDR(AWADDR), .AWVALID(AWVALID),
        .WREADY(WREADY), .WDATA(WDATA), .WVALID(WVALID),
        .BVALID(BVALID), .BREADY(BREADY),
        
        .done(done)
    );

    // -------------------------------------------------------------------------
    // 3. Mô ph?ng B? nh? (Memory Models)
    // -------------------------------------------------------------------------
    // Gi? l?p RAM ngu?n t?i ??a ch? base: 0x1000
    // Gi? l?p RAM ?ích t?i ??a ch? base : 0x2000
    reg [31:0] src_mem [0:15]; 
    reg [31:0] dst_mem [0:15];
    integer i;

    // -------------------------------------------------------------------------
    // 4. Clock Generation & Timeout
    // -------------------------------------------------------------------------
    initial clk = 0;
    always #5 clk = ~clk; // Chu k? 10ns (100MHz)

    initial begin
        #5000;
        $display("[L?I] Timeout! Mô ph?ng ch?y quá lâu do FSM b? treo (Deadlock).");
        $finish;
    end

    // -------------------------------------------------------------------------
    // 5. Logic Mô ph?ng AXI Slave - Kênh ??C (Read Channel)
    // -------------------------------------------------------------------------
    reg [31:0] latched_araddr;
    always @(posedge clk) begin
        if (reset) begin
            ARREADY <= 0;
            RVALID  <= 0;
            RDATA   <= 0;
        end else begin
            // B?t tay AR (Address Read)
            if (ARVALID && !ARREADY && !RVALID) begin
                ARREADY <= 1; // Slave ??ng ý nh?n ??a ch?
            end else if (ARVALID && ARREADY) begin
                ARREADY <= 0;
                latched_araddr <= ARADDR;
                
                // Sau khi nh?n ??a ch?, chu?n b? tr? data ? chu k? sau
                RVALID <= 1;
                // Ánh x? ??a ch? AXI (byte) sang index m?ng (word)
                RDATA  <= src_mem[(ARADDR - 32'h1000) >> 2]; 
            end

            // B?t tay R (Data Read)
            if (RVALID && RREADY) begin
                RVALID <= 0; // ?ã truy?n data thành công
            end
        end
    end

    // -------------------------------------------------------------------------
    // 6. Logic Mô ph?ng AXI Slave - Kênh GHI (Write Channel)
    // -------------------------------------------------------------------------
    reg aw_received, w_received;
    reg [31:0] latched_awaddr;
    reg [31:0] latched_wdata;

    always @(posedge clk) begin
        if (reset) begin
            AWREADY <= 0; WREADY <= 0; BVALID <= 0;
            aw_received <= 0; w_received <= 0;
        end else begin
            // B?t tay kênh AW (Address Write)
            if (AWVALID && !AWREADY && !aw_received) begin
                AWREADY <= 1;
            end else if (AWVALID && AWREADY) begin
                AWREADY <= 0;
                aw_received <= 1;
                latched_awaddr <= AWADDR;
            end

            // B?t tay kênh W (Data Write)
            if (WVALID && !WREADY && !w_received) begin
                WREADY <= 1;
            end else if (WVALID && WREADY) begin
                WREADY <= 0;
                w_received <= 1;
                latched_wdata <= WDATA;
            end

            // G?i B response khi ?ã nh?n ?? C? ??A CH? VÀ DATA
            if (aw_received && w_received && !BVALID) begin
                // L?u data vào RAM ?ích
                dst_mem[(latched_awaddr - 32'h2000) >> 2] <= latched_wdata;
                BVALID <= 1;
                aw_received <= 0; // Reset c?
                w_received <= 0;  // Reset c?
            end else if (BVALID && BREADY) begin
                BVALID <= 0; // Master ?ã nh?n response
            end
        end
    end

    // -------------------------------------------------------------------------
    // 7. K?ch b?n Ki?m tra (Main Test Stimulus)
    // -------------------------------------------------------------------------
    integer errors;
    initial begin
        // Kh?i t?o tín hi?u
        trigger = 0;
        length = 0;
        source_address = 0;
        destination_add = 0;
        errors = 0;

        // Kh?i t?o d? li?u RAM Ngu?n và xóa RAM ?ích
        for (i = 0; i < 16; i = i + 1) begin
            src_mem[i] = 32'hA000_0000 + i; // VD: A0000000, A0000001,...
            dst_mem[i] = 32'h0;
        end

        // Reset DUT
        reset = 1;
        #20;
        reset = 0;
        #20;

        $display("==================================================");
        $display(" B?T ??U TEST AXI4-LITE DMA (FWFT FIFO)");
        $display("==================================================");

        // C?u hình DMA chuy?n 16 bytes (t??ng ???ng 4 words 32-bit)
        source_address  = 32'h0000_1000;
        destination_add = 32'h0000_2000;
        length          = 5'd16; 
        
        // Kích ho?t DMA
        @(posedge clk);
        trigger = 1;
        @(posedge clk);
        trigger = 0;
        
        $display("[%0t] ?ã g?i l?nh Trigger. ?ang ch? DMA x? lý...", $time);

        // Ch? tín hi?u done t? DMA
        @(posedge done);
        $display("[%0t] DMA báo hoàn thành (done = 1)!", $time);

        // ??i thêm vài chu k? ?? RAM ?ích ?n ??nh
        #20;

        $display("==================================================");
        $display(" ??I CHI?U D? LI?U (SELF-CHECKING)");
        $display("==================================================");
        
        // Ki?m tra 4 words ?ã truy?n (16 bytes)
        for (i = 0; i < 4; i = i + 1) begin
            if (dst_mem[i] !== src_mem[i]) begin
                $display(" [FAIL] Word %0d: ??a ch? 0x%0h | Ghi nh?n: 0x%0h | K? v?ng: 0x%0h", 
                         i, 32'h2000 + (i*4), dst_mem[i], src_mem[i]);
                errors = errors + 1;
            end else begin
                $display(" [PASS] Word %0d: ??a ch? 0x%0h | D? li?u ?úng: 0x%0h", 
                         i, 32'h2000 + (i*4), dst_mem[i]);
            end
        end

        $display("==================================================");
        if (errors == 0) begin
            $display(" K?T QU? CU?I CÙNG: ALL PASS !!!");
            $display(" M?ch DMA ho?t ??ng hoàn h?o và không b? treo bus.");
        end else begin
            $display(" K?T QU? CU?I CÙNG: FAILED v?i %0d l?i.", errors);
        end
        $display("==================================================");

        $finish;
    end

    // M? file dump waveform ?? xem trên GTKWave / Vivado
    initial begin
        $dumpfile("dma_waveform.vcd");
        $dumpvars(0, tb_axi4lite_dma);
    end

endmodule
