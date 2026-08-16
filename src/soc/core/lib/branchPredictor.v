`include "core_defs.vh"
module branchPredictor(
    input wire clk,
    input wire rst,
    input wire [`HOLDMASKWIDTH-1:0] stall,
    
    input wire [31:0] ifPc,
    input wire icValid,      // =icToIdBus[32](IC槽ce): 冲刷/复位气泡时为0, 门控 bpE 防孤儿化到气泡槽
    input wire [`REDIRECTWIDTH-1:0] brBus,
    input wire brValid,
    input wire brTaken,
    input wire brIndirect,   // 当前 EX 分支是否 jr(仅jr); 是则不分配进 BTB(jr$ra返回目标多变)。jalr 入 BTB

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

    // 族E速修(Phase1顺手): BTB 写侧打一拍 —— 预测器更新非架构状态, 晚 1 拍生效
    // 语义无影响(误预测本就由 EX 纠正)。切断"EX分支目标加法器(brTarget)->BTB
    // 写CE/D"的深组合路径(120MHz 下最差路径 7.38ns, 12级6xCARRY4)。
    // 注意: brE 的误预测冲刷用途(下方 idPc 清零)保持不打拍, 与 ID 冲刷同拍。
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
            // EX 槽只有真实前进时更新一次；ID hazard 会冒泡替换 EX，
            // 但当前分支仍由 EX->DC 消费，因此以 stall[4] 判定。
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
        else if (brER & ~brTakenR) begin
            // 预测 taken 但实际 not-taken：原位失效，避免下次重复误预测。
            valid <= valid & ~updateHitWay;
        end
        else if (brER & brTakenR & ~brIndirectR) begin
            // taken miss/目标错误：命中 PC 原位改 target，否则才按 LRU 分配。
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

    // icValid 门控: 冲刷/复位气泡拍(ce=0) icPc 可能仍命中 BTB, 若不门控 bpE=1 会被孤儿化到
    // EX 气泡槽 -> branchUnit nojumpErr 乱跳 -> 崩(潜在 bug, 8路曾复现)。只在气泡拍抑制, 无性能损失。
    assign bpE = (|hitWay) & icValid;
    assign bpTarget = (|hitWay) ? branchTarget[hitIndex] : 32'b0;

    // time control
    // ic
    always @ (posedge clk) begin
        if (rst) begin
            icPc <= 32'b0;
        end
        else if (stall[1] == `ADVANCE) begin
            icPc <= ifPc;
        end
    end

    // id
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
            // 分支纠正只需撤销资格。PC/target 在 idBpE=0 时不可见，保持数据位
            // 可避免把 EX 分支目标深组合路径广播到 64 个同步 reset 端点。
            idBpE <= 1'b0;
        end
        else if (stall[2] == `ADVANCE) begin
            idPc <= icPc;
            idBpE <= bpE;
            idBpTarget <= bpTarget;
        end
    end

    // ex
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