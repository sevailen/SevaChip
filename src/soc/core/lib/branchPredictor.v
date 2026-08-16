`include "core_defs.vh"
module branchPredictor(
    input wire clk,
    input wire rst,
    input wire [`HOLDMASKWIDTH-1:0] stall,
    
    input wire [31:0] ifPc,
    input wire icValid,
    input wire [`REDIRECTWIDTH-1:0] brBus,
    input wire brValid,
    input wire brTaken,
    input wire brIndirect,

    output wire [`REDIRECTWIDTH-1:0] bpBus,
    output wire [`REDIRECTWIDTH-1:0] bpToExBus
);

    reg [3:0] valid;
    reg [31:0] branchHistoryPc [3:0];
    (* ram_style = "distributed" *) reg [31:0] branchTarget [3:0];
    reg [2:0] lru;
    wire [3:0] hitWay;
    wire [1:0] hitIndex;
    assign hitIndex = hitWay[0] ? 2'd0
                    : hitWay[1] ? 2'd1
                    : hitWay[2] ? 2'd2
                                : 2'd3;

    reg [31:0] icPc, exPc;
    (* extract_enable = "no" *) reg [31:0] idPc;
    reg idBpE, exBpE;
    (* extract_enable = "no" *) reg [31:0] idBpTarget;
    reg [31:0] exBpTarget;

    wire brE;
    wire [31:0] brTarget;

    wire bpE;
    wire [31:0] bpTarget;

    assign {
        brE,
        brTarget
    } = brBus;

    assign bpBus = {
        bpE,
        bpTarget
    };

    assign bpToExBus = {
        exBpE,
        exBpTarget
    };

    always @ (posedge clk) begin
        if (rst) begin
            lru <= 3'b0;
        end
        else if (hitWay[0]) begin
            lru[0] <= 1'b1;
            lru[2] <= 1'b1;
        end
        else if (hitWay[1]) begin
            lru[0] <= 1'b0;
            lru[2] <= 1'b1;
        end
        else if (hitWay[2]) begin
            lru[1] <= 1'b1;
            lru[2] <= 1'b0;
        end
        else if (hitWay[3]) begin
            lru[1] <= 1'b0;
            lru[2] <= 1'b0;
        end
    end

    // Branch predictor state updates only after the EX stage resolves a branch.
    // The registered update breaks the target path without delaying correction.
    reg brER, brTakenR, brIndirectR;
    reg [31:0] brTargetR, brPcR;
    always @ (posedge clk) begin
        if (rst) begin
            brER <= 1'b0;
            brTakenR <= 1'b0;
            brIndirectR <= 1'b0;
            brTargetR <= 32'b0;
            brPcR <= 32'b0;
        end
        else begin
            // Update once when the EX slot advances; an ID interlock inserts a
            // bubble behind the resolved branch.
            brER <= brValid & (stall[4] == `ADVANCE);
            brTakenR <= brTaken;
            brIndirectR <= brIndirect;
            brTargetR <= brTarget;
            brPcR <= exPc;
        end
    end

    wire [3:0] updateHitWay;
    assign updateHitWay[0] = valid[0] & ~|(branchHistoryPc[0] ^ brPcR);
    assign updateHitWay[1] = valid[1] & ~|(branchHistoryPc[1] ^ brPcR);
    assign updateHitWay[2] = valid[2] & ~|(branchHistoryPc[2] ^ brPcR);
    assign updateHitWay[3] = valid[3] & ~|(branchHistoryPc[3] ^ brPcR);
    wire [3:0] allocWay = !lru[0] & !lru[2] ? 4'b0001
                        :  lru[0] & !lru[2] ? 4'b0010
                        : !lru[1] &  lru[2] ? 4'b0100
                                            : 4'b1000;
    wire [3:0] writeWay = |updateHitWay ? updateHitWay : allocWay;

    always @ (posedge clk) begin
        if (rst) begin
            valid <= 4'b0;
        end
        // A not-taken resolution invalidates only the existing entry matching brPcR.
        else if (brER & ~brTakenR) begin
            valid <= valid & ~updateHitWay;
        end
        // A taken resolution repairs a matching target in place; only a miss uses LRU.
        else if (brER & brTakenR & ~brIndirectR) begin
            if (writeWay[0]) begin
                valid[0] <= 1'b1;
                branchHistoryPc[0] <= brPcR;
                branchTarget[0] <= brTargetR;
            end
            else if (writeWay[1]) begin
                valid[1] <= 1'b1;
                branchHistoryPc[1] <= brPcR;
                branchTarget[1] <= brTargetR;
            end
            else if (writeWay[2]) begin
                valid[2] <= 1'b1;
                branchHistoryPc[2] <= brPcR;
                branchTarget[2] <= brTargetR;
            end
            else begin
                valid[3] <= 1'b1;
                branchHistoryPc[3] <= brPcR;
                branchTarget[3] <= brTargetR;
            end
        end
    end

    assign hitWay[0] = valid[0] & ~|(branchHistoryPc[0]^icPc);
    assign hitWay[1] = valid[1] & ~|(branchHistoryPc[1]^icPc);
    assign hitWay[2] = valid[2] & ~|(branchHistoryPc[2]^icPc);
    assign hitWay[3] = valid[3] & ~|(branchHistoryPc[3]^icPc);

    // A flushed IC bubble can retain a matching PC, so validity gates the BTB hit.
    assign bpE = (|hitWay) & icValid;
    assign bpTarget = (|hitWay) ? branchTarget[hitIndex] : 32'b0;

    always @ (posedge clk) begin
        if (rst) begin
            icPc <= 32'b0;
        end
        else if (stall[1] == `ADVANCE) begin
            icPc <= ifPc;
        end
    end

    always @ (posedge clk) begin
        if (rst) begin
            idPc <= 32'b0;
            idBpE <= 1'b0;
            idBpTarget <= 32'b0;
        end
        else if (stall[2] == `FREEZE && stall[3] == `ADVANCE) begin
            idPc <= 32'b0;
            idBpE <= 1'b0;
            idBpTarget <= 32'b0;
        end
        else if (brE) begin
            // Redirect removes only eligibility; data is ignored while idBpE is low.
            idBpE <= 1'b0;
        end
        else if (stall[2] == `ADVANCE) begin
            idPc <= icPc;
            idBpE <= bpE;
            idBpTarget <= bpTarget;
        end
    end

    always @ (posedge clk) begin
        if (rst) begin
            exPc <= 32'b0;
            exBpE <= 1'b0;
            exBpTarget <= 32'b0;
        end
        else if (stall[4] == `ADVANCE) begin
            // The payload advances whenever EX can accept a slot. An ID hazard
            // inserts only an invalid token, keeping its broad control cone off
            // the 64-bit PC/target register enables.
            exPc <= idPc;
            exBpE <= (stall[3] == `ADVANCE) ? idBpE : 1'b0;
            exBpTarget <= idBpTarget;
        end
    end

endmodule