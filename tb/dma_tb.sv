`timescale 1ns/1ps

module dma_tb;
    localparam integer NUM_CH = 4, ADDR_WIDTH = 16, DATA_WIDTH = 32;
    reg clk = 1'b0, rst_n = 1'b0, cfg_we = 1'b0, mem_ready = 1'b1;
    reg [7:0] cfg_addr = 8'h0;
    reg [31:0] cfg_wdata = 32'h0, mem_rdata = 32'h0;
    wire [31:0] cfg_rdata, mem_wdata;
    wire [15:0] mem_addr;
    wire mem_req, mem_we, irq;

    always #5 clk = ~clk;
    initial begin #300000; $display("FAIL [TIMEOUT]"); $fatal(1); end

    dma_controller #(.NUM_CH(NUM_CH), .ADDR_WIDTH(ADDR_WIDTH), .DATA_WIDTH(DATA_WIDTH)) dut (
        .clk(clk), .rst_n(rst_n), .cfg_we(cfg_we), .cfg_addr(cfg_addr),
        .cfg_wdata(cfg_wdata), .cfg_rdata(cfg_rdata),
        .mem_req(mem_req), .mem_we(mem_we), .mem_addr(mem_addr),
        .mem_wdata(mem_wdata), .mem_rdata(mem_rdata), .mem_ready(mem_ready), .irq(irq)
    );

    reg [31:0] mem [0:511];
    integer seed = 32'h55AA_1234;
    always @(posedge clk) begin
        if (rst_n) begin
            seed <= seed * 32'h41C6_4E6D + 32'h3039;
            mem_ready <= (seed[1:0] != 2'b00);
            if (mem_req && mem_ready) begin
                if (mem_we) mem[mem_addr[10:2]] <= mem_wdata;
                else        mem_rdata <= mem[mem_addr[10:2]];
            end
        end
    end

    task reg_write(input [7:0] addr, input [31:0] data);
        begin
            @(negedge clk); cfg_we = 1'b1; cfg_addr = addr; cfg_wdata = data;
            @(posedge clk); @(negedge clk); cfg_we = 1'b0;
        end
    endtask

    task start_ch(input [1:0] ch, input [15:0] src, input [15:0] dst, input [15:0] len, input [1:0] prio);
        begin
            reg_write({2'b00, ch, 4'h0}, {16'h0, src});
            reg_write({2'b00, ch, 4'h4}, {16'h0, dst});
            reg_write({2'b00, ch, 4'h8}, {16'h0, len});
            reg_write({2'b00, ch, 4'hC}, {29'h0, prio, 1'b1});
        end
    endtask

    integer idx;
    initial begin
        $dumpfile("dma_tb.vcd"); $dumpvars(0, dma_tb);
        for (idx = 0; idx < 512; idx = idx + 1) mem[idx] = 32'hA000_0000 + idx;
        rst_n = 1'b0; repeat (3) @(posedge clk); @(negedge clk); rst_n = 1'b1;

        start_ch(2'd3, 16'h0002, 16'h0100, 16'd4, 2'd1);
        @(posedge clk); #1;
        if (!irq) $fatal(1);
        reg_write(8'h40, 32'hF); reg_write(8'h44, 32'hF);

        start_ch(2'd0, 16'h0000, 16'h0200, 16'd8, 2'd1);
        start_ch(2'd2, 16'h0040, 16'h0300, 16'd6, 2'd3);

        @(negedge clk); cfg_addr = 8'h40;
        while (cfg_rdata[2] !== 1'b1 || cfg_rdata[0] !== 1'b1) @(posedge clk);

        for (idx = 0; idx < 8; idx = idx + 1)
            if (mem[(16'h0200 >> 2) + idx] !== (32'hA000_0000 + idx)) $fatal(1);
        for (idx = 0; idx < 6; idx = idx + 1)
            if (mem[(16'h0300 >> 2) + idx] !== (32'hA000_0010 + idx)) $fatal(1);

        $display("ALL MULTI-CHANNEL DMA TESTS PASSED");
        $finish;
    end
endmodule
