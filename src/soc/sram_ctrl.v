module sram_ctrl(
    input wire clk,
    input wire ramSampleClock,
    input wire resetn,

    inout wire [31:0] base_ram_data,
    output wire [19:0] base_ram_addr,
    output wire [3:0] base_ram_be_n,
    output wire base_ram_ce_n,
    output wire base_ram_oe_n,
    output wire base_ram_we_n,

    inout wire [31:0] ext_ram_data,
    output wire [19:0] ext_ram_addr,
    output wire [3:0] ext_ram_be_n,
    output wire ext_ram_ce_n,
    output wire ext_ram_oe_n,
    output wire ext_ram_we_n,

    input wire ird_req,
    input wire [31:0] ird_addr,
    output wire ireload,
    output wire [255:0] icacheline_new,

    input wire iwr_req,
    input wire [3:0] iwr_wstrb,
    input wire [31:0] iwr_addr,
    input wire [31:0] iwr_data,
    output wire iwr_end,

    input wire bd_en,
    input wire [3:0] bd_wen,
    input wire [31:0] bd_addr,
    output wire [31:0] bd_rdata,
    output wire bd_stallreq,

    input wire data_sram_en,
    input wire [3:0] data_sram_wen,
    input wire [31:0] data_sram_addr,
    input wire [31:0] data_sram_wdata,
    output wire [31:0] data_sram_rdata,
    output wire stallreq
);
    wire [31:0] baseWriteValue;
    wire [31:0] extensionWriteValue;
    (* IOB = "TRUE" *) reg [31:0] sampledExtensionData;

    // Legacy timing probes observe the registered pin metadata through these
    // aliases; the owning registers now live inside the two SRAM engines.
    wire [19:0] base_ram_addr_r = base_ram_addr;
    wire [3:0] base_ram_be_n_r = base_ram_be_n;
    wire [31:0] base_ram_data_r = baseWriteValue;
    wire [19:0] ext_ram_addr_r = ext_ram_addr;
    wire [3:0] ext_ram_be_n_r = ext_ram_be_n;
    wire [31:0] ext_ram_data_r = extensionWriteValue;

    // Compatibility observation points used by the cycle-level regression.
    wire instructionFillActive;
    wire bufferedDataBurst;
    wire bufferMiss;
    wire bufferLineHit;
    wire bufferRefillHit;
    wire [7:0] bufferReadyMask;
    wire [2:0] bufferStartOffset;
    wire bufferPromotionPending;
    wire [2:0] bufferPendingOffset;
    wire bufferRestartPending;
    wire [31:0] bufferReadValue;
    wire [255:0] bufferLineData;
    wire [3:0] bufferWordIndex;
    wire [11:0] sequencerStage;
    wire bufferLineValid;
    wire [16:0] bufferLineTag;

    assign base_ram_data = ~base_ram_we_n ? baseWriteValue : 32'bz;
    assign ext_ram_data = ~ext_ram_we_n ? extensionWriteValue : 32'bz;
    assign bd_rdata = bufferReadValue;
    assign data_sram_rdata = sampledExtensionData;

    always @(posedge ramSampleClock)
        sampledExtensionData <= ext_ram_data;

    (* keep_hierarchy = "yes" *) instructionBurstEngine u_instructionBurst(
        .clk(clk),
        .resetn(resetn),
        .ram_data_in(base_ram_data),
        .ram_data_out(baseWriteValue),
        .ram_addr(base_ram_addr),
        .ram_be_n(base_ram_be_n),
        .ram_ce_n(base_ram_ce_n),
        .ram_oe_n(base_ram_oe_n),
        .ram_we_n(base_ram_we_n),
        .ird_req(ird_req),
        .ird_addr(ird_addr),
        .ireload(ireload),
        .icacheline_new(icacheline_new),
        .iwr_req(iwr_req),
        .iwr_wstrb(iwr_wstrb),
        .iwr_addr(iwr_addr),
        .iwr_data(iwr_data),
        .iwr_end(iwr_end),
        .bd_en(bd_en),
        .bd_wen(bd_wen),
        .bd_addr(bd_addr),
        .bd_stallreq(bd_stallreq),
        .instructionFillActive(instructionFillActive),
        .bufferedDataBurst(bufferedDataBurst),
        .bufferMiss(bufferMiss),
        .bufferLineHit(bufferLineHit),
        .bufferRefillHit(bufferRefillHit),
        .bufferReadyMask(bufferReadyMask),
        .bufferStartOffset(bufferStartOffset),
        .bufferPromotionPending(bufferPromotionPending),
        .bufferPendingOffset(bufferPendingOffset),
        .bufferRestartPending(bufferRestartPending),
        .bufferReadValue(bufferReadValue),
        .bufferLineData(bufferLineData),
        .bufferWordIndex(bufferWordIndex),
        .sequencerStage(sequencerStage),
        .bufferLineValid(bufferLineValid),
        .bufferLineTag(bufferLineTag)
    );

    (* keep_hierarchy = "yes" *) extensionRamEngine u_extensionAccess(
        .clk(clk),
        .resetn(resetn),
        .data_sram_en(data_sram_en),
        .data_sram_wen(data_sram_wen),
        .data_sram_addr(data_sram_addr),
        .data_sram_wdata(data_sram_wdata),
        .ram_data_out(extensionWriteValue),
        .ram_addr(ext_ram_addr),
        .ram_be_n(ext_ram_be_n),
        .ram_ce_n(ext_ram_ce_n),
        .ram_oe_n(ext_ram_oe_n),
        .ram_we_n(ext_ram_we_n),
        .stallreq(stallreq)
    );
endmodule

module instructionBurstEngine(
    input wire clk,
    input wire resetn,
    input wire [31:0] ram_data_in,
    output wire [31:0] ram_data_out,
    output wire [19:0] ram_addr,
    output wire [3:0] ram_be_n,
    output wire ram_ce_n,
    output wire ram_oe_n,
    output wire ram_we_n,

    input wire ird_req,
    input wire [31:0] ird_addr,
    output reg ireload,
    output reg [255:0] icacheline_new,

    input wire iwr_req,
    input wire [3:0] iwr_wstrb,
    input wire [31:0] iwr_addr,
    input wire [31:0] iwr_data,
    output reg iwr_end,

    input wire bd_en,
    input wire [3:0] bd_wen,
    input wire [31:0] bd_addr,
    output wire bd_stallreq,

    output wire instructionFillActive,
    output reg bufferedDataBurst,
    output wire bufferMiss,
    output wire bufferLineHit,
    output wire bufferRefillHit,
    output reg [7:0] bufferReadyMask,
    output reg [2:0] bufferStartOffset,
    output reg bufferPromotionPending,
    output reg [2:0] bufferPendingOffset,
    output reg bufferRestartPending,
    output reg [31:0] bufferReadValue,
    output wire [255:0] bufferLineData,
    output wire [3:0] bufferWordIndex,
    output wire [11:0] sequencerStage,
    output reg bufferLineValid,
    output reg [16:0] bufferLineTag
);
    localparam [2:0] BASE_WAIT = 3'd0;
    localparam [2:0] BASE_WRITE_STROBE = 3'd1;
    localparam [2:0] BASE_WRITE_FINISH = 3'd2;
    localparam [2:0] BASE_FETCH = 3'd3;
    localparam [2:0] BASE_SETTLE = 3'd4;

    reg [2:0] basePhase;
    reg [2:0] timingRing;
    reg [3:0] requestSlot;
    reg [3:0] receiveSlot;
    reg [19:0] nextFetchAddress;

    reg [31:0] base_ram_data_r;
    (* IOB = "TRUE", extract_enable = "no" *) reg [19:0] base_ram_addr_r;
    reg [3:0] base_ram_be_n_r;
    reg base_ram_ce_n_r;
    reg base_ram_oe_n_r;
    reg base_ram_we_n_r;
    (* IOB = "TRUE" *) reg [31:0] base_ram_data_r_in;

    reg [31:0] lineWord0;
    reg [31:0] lineWord1;
    reg [31:0] lineWord2;
    reg [31:0] lineWord3;
    reg [31:0] lineWord4;
    reg [31:0] lineWord5;
    reg [31:0] lineWord6;
    reg [31:0] lineWord7;

    wire bufferReadRequest;
    wire bufferTagMatch;

    assign ram_data_out = base_ram_data_r;
    assign ram_addr = base_ram_addr_r;
    assign ram_be_n = base_ram_be_n_r;
    assign ram_ce_n = base_ram_ce_n_r;
    assign ram_oe_n = base_ram_oe_n_r;
    assign ram_we_n = base_ram_we_n_r;

    assign instructionFillActive = (basePhase == BASE_FETCH);
    assign bufferWordIndex = receiveSlot;
    assign sequencerStage = ((basePhase == BASE_WAIT) || (basePhase == BASE_FETCH)) ? 12'b1 :
                     (basePhase == BASE_WRITE_STROBE) ? (12'b1 << 3) :
                     (basePhase == BASE_WRITE_FINISH) ? (12'b1 << 4) : 12'b0;

    assign bufferLineData[31:0] = lineWord0;
    assign bufferLineData[63:32] = lineWord1;
    assign bufferLineData[95:64] = lineWord2;
    assign bufferLineData[127:96] = lineWord3;
    assign bufferLineData[159:128] = lineWord4;
    assign bufferLineData[191:160] = lineWord5;
    assign bufferLineData[223:192] = lineWord6;
    assign bufferLineData[255:224] = lineWord7;

    assign bufferReadRequest = bd_en & ~(|bd_wen);
    assign bufferTagMatch = ~|(bd_addr[21:5] ^ bufferLineTag);
    assign bufferLineHit = bufferReadRequest & bufferLineValid & bufferTagMatch;
    assign bufferRefillHit = bufferReadRequest & instructionFillActive & bufferedDataBurst & bufferTagMatch &
                       (bufferReadyMask[bd_addr[4:2]] | bufferRestartPending);
    assign bufferMiss = bufferReadRequest & ~(bufferLineHit | bufferRefillHit);
    assign bd_stallreq = bufferMiss;

    function [31:0] chooseBufferedWord;
        input [2:0] index;
        begin
            case (index)
                3'd0: chooseBufferedWord = lineWord0;
                3'd1: chooseBufferedWord = lineWord1;
                3'd2: chooseBufferedWord = lineWord2;
                3'd3: chooseBufferedWord = lineWord3;
                3'd4: chooseBufferedWord = lineWord4;
                3'd5: chooseBufferedWord = lineWord5;
                3'd6: chooseBufferedWord = lineWord6;
                default: chooseBufferedWord = lineWord7;
            endcase
        end
    endfunction

    always @(posedge clk)
        base_ram_data_r_in <= ram_data_in;

    always @(posedge clk)
        bufferReadValue <= chooseBufferedWord(bd_addr[4:2]);

    always @(posedge clk) begin
        if (!resetn) begin
            basePhase <= BASE_WAIT;
            timingRing <= 3'b001;
            requestSlot <= 4'b0;
            receiveSlot <= 4'b0;
            nextFetchAddress <= 20'b0;

            base_ram_addr_r <= 20'b0;
            base_ram_be_n_r <= 4'b0;
            base_ram_ce_n_r <= 1'b1;
            base_ram_oe_n_r <= 1'b1;
            base_ram_we_n_r <= 1'b1;
            base_ram_data_r <= 32'b0;

            ireload <= 1'b0;
            iwr_end <= 1'b0;
            bufferLineTag <= 17'b0;
            bufferLineValid <= 1'b0;
            bufferReadyMask <= 8'b0;
            bufferStartOffset <= 3'b0;
            bufferPromotionPending <= 1'b0;
            bufferPendingOffset <= 3'b0;
            bufferRestartPending <= 1'b0;
            bufferedDataBurst <= 1'b0;
        end else begin
            case (basePhase)
                BASE_WAIT: begin
                    ireload <= 1'b0;
                    iwr_end <= 1'b0;
                    if (iwr_req) begin
                        base_ram_addr_r <= iwr_addr[21:2];
                        base_ram_be_n_r <= ~iwr_wstrb;
                        base_ram_ce_n_r <= 1'b0;
                        base_ram_oe_n_r <= 1'b1;
                        base_ram_we_n_r <= 1'b0;
                        base_ram_data_r <= iwr_data;
                        basePhase <= BASE_WRITE_STROBE;
                        if (bufferLineValid & ~|(iwr_addr[21:5] ^ bufferLineTag)) begin
                            bufferLineValid <= 1'b0;
                            bufferReadyMask <= 8'b0;
                            bufferStartOffset <= 3'b0;
                            bufferPromotionPending <= 1'b0;
                            bufferPendingOffset <= 3'b0;
                            bufferRestartPending <= 1'b0;
                        end
                    end else if (ird_req) begin
                        base_ram_addr_r <= ird_addr[21:2];
                        nextFetchAddress <= ird_addr[21:2] + 1'b1;
                        base_ram_be_n_r <= 4'b0;
                        base_ram_ce_n_r <= 1'b0;
                        base_ram_oe_n_r <= 1'b0;
                        base_ram_we_n_r <= 1'b1;
                        base_ram_data_r <= 32'b0;
                        requestSlot <= 4'd1;
                        receiveSlot <= 4'd0;
                        timingRing <= 3'b001;
                        basePhase <= BASE_FETCH;
                        bufferedDataBurst <= 1'b0;
                        icacheline_new <= 256'b0;
                    end else if (bufferMiss) begin
                        base_ram_addr_r <= {bd_addr[21:5], 3'b0};
                        nextFetchAddress <= {bd_addr[21:5], 3'b0} + 1'b1;
                        base_ram_be_n_r <= 4'b0;
                        base_ram_ce_n_r <= 1'b0;
                        base_ram_oe_n_r <= 1'b0;
                        base_ram_we_n_r <= 1'b1;
                        base_ram_data_r <= 32'b0;
                        requestSlot <= 4'd1;
                        receiveSlot <= 4'd0;
                        timingRing <= 3'b001;
                        basePhase <= BASE_FETCH;
                        bufferedDataBurst <= 1'b1;
                        bufferLineTag <= bd_addr[21:5];
                        bufferLineValid <= 1'b0;
                        bufferReadyMask <= 8'b0;
                        bufferStartOffset <= bd_addr[4:2];
                        bufferPromotionPending <= 1'b0;
                        bufferPendingOffset <= 3'b0;
                        bufferRestartPending <= 1'b0;
                    end
                end

                BASE_WRITE_STROBE: begin
                    basePhase <= BASE_WRITE_FINISH;
                    iwr_end <= 1'b1;
                end

                BASE_WRITE_FINISH: begin
                    base_ram_we_n_r <= 1'b1;
                    base_ram_ce_n_r <= 1'b1;
                    base_ram_oe_n_r <= 1'b1;
                    basePhase <= BASE_WAIT;
                    iwr_end <= 1'b0;
                end

                BASE_FETCH: begin
                    ireload <= 1'b0;
                    timingRing <= {timingRing[1:0], timingRing[2]};

                    if (bufferPromotionPending) begin
                        bufferReadyMask[bufferPendingOffset] <= 1'b1;
                        bufferPromotionPending <= 1'b0;
                        bufferRestartPending <= 1'b0;
                        if (bufferRestartPending)
                            bufferStartOffset <= 3'b0;
                    end

                    if (timingRing[2] && (requestSlot < 4'd8)) begin
                        base_ram_addr_r <= nextFetchAddress;
                        nextFetchAddress <= nextFetchAddress + 1'b1;
                        requestSlot <= requestSlot + 1'b1;
                    end

                    if (timingRing[0] && (requestSlot >= 4'd2) &&
                        (receiveSlot < 4'd8)) begin
                        if (bufferedDataBurst) begin
                            case (receiveSlot[2:0])
                                3'd0: lineWord0 <= base_ram_data_r_in;
                                3'd1: lineWord1 <= base_ram_data_r_in;
                                3'd2: lineWord2 <= base_ram_data_r_in;
                                3'd3: lineWord3 <= base_ram_data_r_in;
                                3'd4: lineWord4 <= base_ram_data_r_in;
                                3'd5: lineWord5 <= base_ram_data_r_in;
                                3'd6: lineWord6 <= base_ram_data_r_in;
                                3'd7: lineWord7 <= base_ram_data_r_in;
                            endcase
                            if (receiveSlot != 4'd7) begin
                                bufferPromotionPending <= 1'b1;
                                bufferPendingOffset <= receiveSlot[2:0];
                                bufferRestartPending <=
                                    (bufferStartOffset == receiveSlot[2:0]);
                            end
                        end else begin
                            case (receiveSlot[2:0])
                                3'd0: icacheline_new[31:0] <= base_ram_data_r_in;
                                3'd1: icacheline_new[63:32] <= base_ram_data_r_in;
                                3'd2: icacheline_new[95:64] <= base_ram_data_r_in;
                                3'd3: icacheline_new[127:96] <= base_ram_data_r_in;
                                3'd4: icacheline_new[159:128] <= base_ram_data_r_in;
                                3'd5: icacheline_new[191:160] <= base_ram_data_r_in;
                                3'd6: icacheline_new[223:192] <= base_ram_data_r_in;
                                3'd7: icacheline_new[255:224] <= base_ram_data_r_in;
                            endcase
                        end
                        receiveSlot <= receiveSlot + 1'b1;

                        if (receiveSlot == 4'd7) begin
                            if (bufferedDataBurst) begin
                                bufferLineValid <= 1'b1;
                                bufferReadyMask <= 8'hff;
                                bufferStartOffset <= 3'b0;
                                bufferPromotionPending <= 1'b0;
                                bufferPendingOffset <= 3'b0;
                                bufferRestartPending <= 1'b0;
                            end else begin
                                ireload <= 1'b1;
                            end
                            basePhase <= BASE_SETTLE;
                            base_ram_ce_n_r <= 1'b1;
                            base_ram_oe_n_r <= 1'b1;
                            base_ram_addr_r <= 20'b0;
                        end
                    end
                end

                default: begin
                    basePhase <= BASE_WAIT;
                    ireload <= 1'b0;
                    iwr_end <= 1'b0;
                    base_ram_addr_r <= 20'b0;
                    base_ram_be_n_r <= 4'b0;
                    base_ram_ce_n_r <= 1'b1;
                    base_ram_oe_n_r <= 1'b1;
                    base_ram_we_n_r <= 1'b1;
                    base_ram_data_r <= 32'b0;
                end
            endcase
        end
    end
endmodule

module extensionRamEngine(
    input wire clk,
    input wire resetn,
    input wire data_sram_en,
    input wire [3:0] data_sram_wen,
    input wire [31:0] data_sram_addr,
    input wire [31:0] data_sram_wdata,
    output wire [31:0] ram_data_out,
    output wire [19:0] ram_addr,
    output wire [3:0] ram_be_n,
    output wire ram_ce_n,
    output wire ram_oe_n,
    output wire ram_we_n,
    output wire stallreq
);
    localparam [1:0] EXTENSION_WAIT = 2'd0;
    localparam [1:0] EXTENSION_READ_FINISH = 2'd1;
    localparam [1:0] EXTENSION_WRITE_STROBE = 2'd2;
    localparam [1:0] EXTENSION_WRITE_FINISH = 2'd3;

    reg [1:0] extensionPhase;
    reg extensionReady;
    reg [31:0] ext_ram_data_r;
    reg [19:0] ext_ram_addr_r;
    reg [3:0] ext_ram_be_n_r;
    reg ext_ram_ce_n_r;
    reg ext_ram_oe_n_r;
    reg ext_ram_we_n_r;

    assign ram_data_out = ext_ram_data_r;
    assign ram_addr = ext_ram_addr_r;
    assign ram_be_n = ext_ram_be_n_r;
    assign ram_ce_n = ext_ram_ce_n_r;
    assign ram_oe_n = ext_ram_oe_n_r;
    assign ram_we_n = ext_ram_we_n_r;

    assign stallreq = (data_sram_en & ~(|data_sram_wen) & ~extensionReady) |
                      (data_sram_en & (|data_sram_wen) &
                       (extensionPhase != EXTENSION_WAIT));

    always @(posedge clk) begin
        if (!resetn) begin
            extensionPhase <= EXTENSION_WAIT;
            extensionReady <= 1'b0;
            ext_ram_addr_r <= 20'b0;
            ext_ram_be_n_r <= 4'b0;
            ext_ram_ce_n_r <= 1'b1;
            ext_ram_oe_n_r <= 1'b1;
            ext_ram_we_n_r <= 1'b1;
            ext_ram_data_r <= 32'b0;
        end else begin
            case (extensionPhase)
                EXTENSION_WAIT: begin
                    ext_ram_addr_r <= data_sram_addr[21:2];
                    ext_ram_be_n_r <= (|data_sram_wen) ? ~data_sram_wen : 4'b0;
                    ext_ram_ce_n_r <= ~data_sram_en;
                    ext_ram_oe_n_r <= ~(data_sram_en & ~(|data_sram_wen));
                    ext_ram_we_n_r <= ~(data_sram_en & (|data_sram_wen));
                    ext_ram_data_r <= data_sram_wdata;
                    if (data_sram_en & ~(|data_sram_wen)) begin
                        extensionPhase <= EXTENSION_READ_FINISH;
                        extensionReady <= 1'b1;
                    end else if (data_sram_en & (|data_sram_wen)) begin
                        extensionPhase <= EXTENSION_WRITE_STROBE;
                        extensionReady <= 1'b0;
                    end
                end

                EXTENSION_READ_FINISH: begin
                    extensionPhase <= EXTENSION_WAIT;
                    extensionReady <= 1'b0;
                end

                EXTENSION_WRITE_STROBE: begin
                    extensionPhase <= EXTENSION_WRITE_FINISH;
                    extensionReady <= 1'b1;
                end

                default: begin
                    ext_ram_we_n_r <= 1'b1;
                    ext_ram_ce_n_r <= 1'b1;
                    ext_ram_oe_n_r <= 1'b1;
                    extensionPhase <= EXTENSION_WAIT;
                    extensionReady <= 1'b0;
                end
            endcase
        end
    end
endmodule
