`timescale 1ns/1ps

module dma_controller #(
    parameter integer NUM_CH     = 4,
    parameter integer ADDR_WIDTH = 16,
    parameter integer DATA_WIDTH = 32
) (
    input  wire                  clk,
    input  wire                  rst_n,
    input  wire                  cfg_we,
    input  wire [7:0]            cfg_addr,
    input  wire [DATA_WIDTH-1:0] cfg_wdata,
    output reg  [DATA_WIDTH-1:0] cfg_rdata,
    output reg                   mem_req,
    output reg                   mem_we,
    output reg  [ADDR_WIDTH-1:0] mem_addr,
    output reg  [DATA_WIDTH-1:0] mem_wdata,
    input  wire [DATA_WIDTH-1:0] mem_rdata,
    input  wire                  mem_ready,
    output wire                  irq
);
    localparam [1:0] ST_IDLE = 2'd0, ST_READ = 2'd1, ST_WRITE = 2'd2;

    reg [ADDR_WIDTH-1:0] ch_src [0:NUM_CH-1], ch_dst [0:NUM_CH-1];
    reg [15:0]           ch_len [0:NUM_CH-1];
    reg [1:0]            ch_prio [0:NUM_CH-1];
    reg [NUM_CH-1:0]     ch_active, irq_status, err_status;

    reg [1:0]            state, cur_ch;
    reg [ADDR_WIDTH-1:0] cur_src, cur_dst;
    reg [15:0]           cur_rem;

    assign irq = |irq_status;

    reg       arb_valid;
    reg [1:0] arb_ch, best_prio;
    integer   ai;

    always @(*) begin
        arb_valid = 1'b0; arb_ch = 2'd0; best_prio = 2'd0;
        for (ai = 0; ai < NUM_CH; ai = ai + 1) begin
            if (ch_active[ai] && (!arb_valid || (ch_prio[ai] > best_prio))) begin
                arb_valid = 1'b1; arb_ch = ai[1:0]; best_prio = ch_prio[ai];
            end
        end
    end

    wire [1:0] cfg_ch_sel = cfg_addr[5:4];
    always @(*) begin
        cfg_rdata = {DATA_WIDTH{1'b0}};
        if (cfg_addr[6] == 1'b0) begin
            case (cfg_addr[3:2])
                2'd0: cfg_rdata[ADDR_WIDTH-1:0] = ch_src[cfg_ch_sel];
                2'd1: cfg_rdata[ADDR_WIDTH-1:0] = ch_dst[cfg_ch_sel];
                2'd2: cfg_rdata[15:0]           = ch_len[cfg_ch_sel];
                2'd3: cfg_rdata[2:0]            = {ch_prio[cfg_ch_sel], ch_active[cfg_ch_sel]};
            endcase
        end else if (cfg_addr[3:2] == 2'd0) cfg_rdata[NUM_CH-1:0] = irq_status;
        else if (cfg_addr[3:2] == 2'd1)      cfg_rdata[NUM_CH-1:0] = err_status;
    end

    wire _unused_cfg = &{1'b0, cfg_addr[7], cfg_addr[1:0], cfg_wdata[31:16]};

    integer i;
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            state <= ST_IDLE; cur_ch <= 2'd0; cur_src <= 0; cur_dst <= 0; cur_rem <= 0;
            mem_req <= 0; mem_we <= 0; mem_addr <= 0; mem_wdata <= 0;
            ch_active <= 0; irq_status <= 0; err_status <= 0;
            for (i = 0; i < NUM_CH; i = i + 1) begin
                ch_src[i] <= 0; ch_dst[i] <= 0; ch_len[i] <= 0; ch_prio[i] <= 0;
            end
        end else begin
            if (cfg_we) begin
                if (cfg_addr[6] == 1'b0) begin
                    case (cfg_addr[3:2])
                        2'd0: ch_src[cfg_ch_sel] <= cfg_wdata[ADDR_WIDTH-1:0];
                        2'd1: ch_dst[cfg_ch_sel] <= cfg_wdata[ADDR_WIDTH-1:0];
                        2'd2: ch_len[cfg_ch_sel] <= cfg_wdata[15:0];
                        2'd3: begin
                            ch_prio[cfg_ch_sel] <= cfg_wdata[2:1];
                            if (cfg_wdata[0]) begin
                                if (ch_len[cfg_ch_sel] == 16'd0 || ch_src[cfg_ch_sel][1:0] != 2'b00 || ch_dst[cfg_ch_sel][1:0] != 2'b00) begin
                                    err_status[cfg_ch_sel] <= 1'b1; irq_status[cfg_ch_sel] <= 1'b1;
                                end else ch_active[cfg_ch_sel] <= 1'b1;
                            end
                        end
                    endcase
                end else if (cfg_addr[3:2] == 2'd0) irq_status <= irq_status & ~cfg_wdata[NUM_CH-1:0];
                else if (cfg_addr[3:2] == 2'd1)      err_status <= err_status & ~cfg_wdata[NUM_CH-1:0];
            end

            case (state)
                ST_IDLE: begin
                    mem_req <= 1'b0; mem_we <= 1'b0;
                    if (arb_valid) begin
                        cur_ch <= arb_ch; cur_src <= ch_src[arb_ch]; cur_dst <= ch_dst[arb_ch]; cur_rem <= ch_len[arb_ch];
                        mem_req <= 1'b1; mem_we <= 1'b0; mem_addr <= ch_src[arb_ch]; state <= ST_READ;
                    end
                end
                ST_READ: begin
                    if (mem_ready) begin
                        mem_req <= 1'b1; mem_we <= 1'b1; mem_addr <= cur_dst; mem_wdata <= mem_rdata; state <= ST_WRITE;
                    end
                end
                ST_WRITE: begin
                    if (mem_ready) begin
                        if (cur_rem == 16'd1) begin
                            mem_req <= 1'b0; mem_we <= 1'b0; ch_active[cur_ch] <= 1'b0; irq_status[cur_ch] <= 1'b1; state <= ST_IDLE;
                        end else begin
                            cur_rem <= cur_rem - 16'd1;
                            cur_src <= cur_src + {{(ADDR_WIDTH-3){1'b0}}, 3'd4};
                            cur_dst <= cur_dst + {{(ADDR_WIDTH-3){1'b0}}, 3'd4};
                            mem_req <= 1'b1; mem_we <= 1'b0;
                            mem_addr <= cur_src + {{(ADDR_WIDTH-3){1'b0}}, 3'd4}; state <= ST_READ;
                        end
                    end
                end
                default: state <= ST_IDLE;
            endcase
        end
    end
endmodule
