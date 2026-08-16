module iCache(
    input wire clk,
    input wire resetn,

    output wire stallreq,

    // Fetch SRAM port. This cache is read-only from the CPU side.
    input wire sram_en,
    input wire [3:0] sram_wen,
    input wire [31:0] sram_addr,
    input wire [31:0] sram_wdata,
    output wire [31:0] sram_rdata,

    // Retained invalidation input for parent-interface compatibility.
    input wire inv_en,
    input wire [31:0] inv_addr,

    // BaseRAM store adapter.
    input wire store_en,
    input wire [3:0] store_wen,
    input wire [31:0] store_addr,
    input wire [31:0] store_wdata,
    input wire store_end,
    output wire store_stallreq,
    output wire wr_req,
    output wire [3:0] wr_wstrb,
    output wire [31:0] wr_addr,
    output wire [31:0] wr_data,

    // Refill interface.
    output wire rd_req,
    output wire [31:0] rd_addr,
    input wire reload,
    input wire [255:0] cacheline_new
);
    wire [20:0] tagWay0;
    wire [20:0] tagWay1;
    wire [20:0] tag;
    wire [5:0] index;
    wire [4:0] offset;
    wire [7:0] bankSel;

    reg [63:0] lruR;
    reg lru_r;
    reg [5:0] lruHitIndexR;
    reg lruHitWay0R;
    reg lruHitWay1R;
    reg [63:0] validWay0;
    reg [63:0] validWay1;

    wire hit;
    wire hitWay0;
    wire hitWay1;
    wire miss;
    wire reloadWay0;
    wire reloadWay1;

    wire [7:0] bankEnWay0;
    wire [7:0] bankEnWay1;
    wire [3:0] bankWenWay0;
    wire [3:0] bankWenWay1;

    wire [15:0] bankEnByWay;
    wire [7:0] bankWenByWay;
    wire [31:0] rdataWay0;
    wire [31:0] rdataWay1;

    reg [2:0] wordSelR;
    reg waySelR;
    reg selectValidR;

    assign {tag, index, offset} = sram_addr;
    assign bankSel = 8'b1 << offset[4:2];

    // The live request fields remain held by the globally stalled producer.
    assign wr_req = store_en & (|store_wen);
    assign wr_wstrb = store_wen;
    assign wr_addr = store_addr;
    assign wr_data = store_wdata;
    assign store_stallreq = wr_req & ~store_end;

    // lruR points at the least-recently-used way for each set. Register hit
    // metadata first so the tag compare and PC path do not fan out to all sets.
    always @ (posedge clk) begin
        if (!resetn) begin
            lruHitIndexR <= 6'b0;
            lruHitWay0R <= 1'b0;
            lruHitWay1R <= 1'b0;
        end
        else begin
            lruHitIndexR <= index;
            lruHitWay0R <= hitWay0;
            lruHitWay1R <= hitWay1;
        end
    end

    always @ (posedge clk) begin
        if (!resetn) begin
            lruR <= 64'b0;
        end
        else if (reload) begin
            lruR[index] <= ~lruR[index];
        end
        else if (lruHitWay0R) begin
            lruR[lruHitIndexR] <= 1'b1;
        end
        else if (lruHitWay1R) begin
            lruR[lruHitIndexR] <= 1'b0;
        end
    end

    // Keep the registered victim selection on the existing edge. A hit event
    // pending for this set is newer than lruR and must be visible to a following
    // miss before the deferred array update commits.
    always @ (posedge clk) begin
        if (!resetn) begin
            lru_r <= 1'b0;
        end
        else if ((lruHitIndexR == index) & lruHitWay0R) begin
            lru_r <= 1'b1;
        end
        else if ((lruHitIndexR == index) & lruHitWay1R) begin
            lru_r <= 1'b0;
        end
        else begin
            lru_r <= lruR[index];
        end
    end

    // Invalidate one cycle after write completion. The retained invalidation
    // input permits the unchanged parent interface; the production parent
    // drives completion through store_end.
    reg invEnR;
    reg [5:0] invIndexR;
    always @ (posedge clk) begin
        if (!resetn) begin
            invEnR <= 1'b0;
            invIndexR <= 6'b0;
        end
        else begin
            invEnR <= store_end | inv_en;
            invIndexR <= store_end ? store_addr[10:5] : inv_addr[10:5];
        end
    end

    always @ (posedge clk) begin
        if (!resetn) begin
            validWay0 <= 64'b0;
            validWay1 <= 64'b0;
        end
        else begin
            if (reloadWay0) begin
                validWay0[index] <= 1'b1;
            end
            if (reloadWay1) begin
                validWay1[index] <= 1'b1;
            end
            // Invalidation wins over a same-edge reload of the same set.
            if (invEnR) begin
                validWay0[invIndexR] <= 1'b0;
                validWay1[invIndexR] <= 1'b0;
            end
        end
    end

    assign reloadWay0 = reload & ~lru_r;
    assign reloadWay1 = reload & lru_r;

    // Tag RAM reads remain asynchronous; refill writes remain on the original edge.
    icache_tag u0Tag(
        .clk (clk),
        .we  (reloadWay0),
        .a   (index),
        .d   (tag),
        .spo (tagWay0)
    );

    icache_tag u1Tag(
        .clk (clk),
        .we  (reloadWay1),
        .a   (index),
        .d   (tag),
        .spo (tagWay1)
    );

    assign hitWay0 = sram_en & (~|({1'b1, tag} ^ {validWay0[index], tagWay0}));
    assign hitWay1 = sram_en & (~|({1'b1, tag} ^ {validWay1[index], tagWay1}));
    assign hit = hitWay0 | hitWay1;
    assign miss = sram_en & ~(|sram_wen) & ~hit;
    assign stallreq = miss;

    // A miss stalls immediately. Its aligned line address is registered and
    // held until the existing reload pulse completes the request.
    reg missPending;
    reg [31:5] missLineAddrR;
    always @ (posedge clk) begin
        if (!resetn) begin
            missPending <= 1'b0;
            missLineAddrR <= 27'b0;
        end
        else begin
            if (!missPending) begin
                missLineAddrR <= sram_addr[31:5];
            end
            if (reload) begin
                missPending <= 1'b0;
            end
            else if (miss) begin
                missPending <= 1'b1;
            end
        end
    end

    assign rd_req = missPending;
    assign rd_addr = {missLineAddrR, 5'b0};

    // Hits read one selected word bank. Refill writes all eight banks of the
    // registered victim way, preserving bank 0 at cacheline_new[31:0].
    assign bankEnWay0 = reloadWay0 ? 8'hff : bankSel & {8{hitWay0}};
    assign bankEnWay1 = reloadWay1 ? 8'hff : bankSel & {8{hitWay1}};
    assign bankWenWay0 = reloadWay0 ? 4'hf : 4'b0;
    assign bankWenWay1 = reloadWay1 ? 4'hf : 4'b0;
    assign bankEnByWay = {bankEnWay1, bankEnWay0};
    assign bankWenByWay = {bankWenWay1, bankWenWay0};

    iCacheBankMatrix uBankMatrix(
        .clk           (clk),
        .index         (index),
        .cacheline_new (cacheline_new),
        .bankEnByWay   (bankEnByWay),
        .bankWenByWay  (bankWenByWay),
        .wordSel       (wordSelR),
        .rdataWay0     (rdataWay0),
        .rdataWay1     (rdataWay1)
    );

    // Keep the selected word and hit way aligned with synchronous bank output.
    // waySelR is zero for a way-0 hit and one otherwise, preserving the old
    // way-1 fallback when neither way hits.
    always @ (posedge clk) begin
        if (!resetn) begin
            wordSelR <= 3'b0;
            waySelR <= 1'b1;
            selectValidR <= 1'b0;
        end
        else begin
            wordSelR <= offset[4:2];
            waySelR <= hitWay0 ? 1'b0 : 1'b1;
            selectValidR <= 1'b1;
        end
    end

    assign sram_rdata = selectValidR
                      ? (waySelR ? rdataWay1 : rdataWay0)
                      : 32'b0;
endmodule

module iCacheBankMatrix(
    input wire clk,
    input wire [5:0] index,
    input wire [255:0] cacheline_new,
    input wire [15:0] bankEnByWay,
    input wire [7:0] bankWenByWay,
    input wire [2:0] wordSel,
    output wire [31:0] rdataWay0,
    output wire [31:0] rdataWay1
);
    wire [511:0] bankDout;

    genvar wayGen;
    genvar bankGen;
    generate
        for (wayGen = 0; wayGen < 2; wayGen = wayGen + 1) begin: genWay
            for (bankGen = 0; bankGen < 8; bankGen = bankGen + 1) begin: genBank
                cache_bank uBank(
                    .clka  (clk),
                    .ena   (bankEnByWay[wayGen * 8 + bankGen]),
                    .wea   (bankWenByWay[wayGen * 4 +: 4]),
                    .addra (index),
                    .dina  (cacheline_new[bankGen * 32 +: 32]),
                    .douta (bankDout[(wayGen * 8 + bankGen) * 32 +: 32])
                );
            end
        end
    endgenerate

    assign rdataWay0 = bankDout[wordSel * 32 +: 32];
    assign rdataWay1 = bankDout[(8 + wordSel) * 32 +: 32];
endmodule
