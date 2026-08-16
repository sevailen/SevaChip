`include "lib/core_defs.vh"
`include "lib/control_token.vh"
`define CONF_ADDR_INST 32'h8000_0000
`define CONF_ADDR_DATA 32'h8040_0000
`define CONF_ADDR_MASK 32'hffc0_0000
module EX(
    input wire clk,
    input wire rst,
    // input wire flush,
    input wire [`HOLDMASKWIDTH-1:0] stall,
    input wire boothCaptureAdvanceA,
    input wire boothCaptureAdvanceB,
    output wire executeInterlock,
    output wire [`REDIRECTWIDTH-1:0] brBus,
    output wire exBrIndirect,   // jr/jalr 标志, 送预测器以排除出 BTB
    output wire exBrValid,
    output wire exBrTaken,
    input wire [`REDIRECTWIDTH-1:0] bpToExBus,

    input wire [`ISSUEOPERANDWIDTH-1:0] idToExPayload,
    input wire [`ISSUEPACKETWIDTH-1:0] idToExToken,
    input wire idMulValid,
    input wire idMulSigned,
    input wire [31:0] idMulOperand1,
    input wire [31:0] idMulOperand2,
    input wire [`MEMORYBYPASSWIDTH-1:0] memToRfBus,
    input wire [`DISPATCHBYPASSWIDTH-1:0] dcToRfBus,

    output wire [`DISPATCHFRAMEWIDTH-1:0] exToDcPayload,
    output wire [`DISPATCHPACKETWIDTH-1:0] exToDcToken,
    output wire [63:0] mulResultToDc,

    output wire [`EXECUTEBYPASSWIDTH-1:0] exToRfBus,

    output wire data_sram_en,
    output wire [3:0] data_sram_wen,
    output wire [31:0] data_sram_addr,
    output wire [31:0] data_sram_wdata
);

    reg [`ISSUEOPERANDWIDTH-1:0] issueOperandsR;
    reg [`ISSUEPACKETWIDTH-1:0] issuePacketR;

    // ID hazards insert an EX bubble, while downstream stalls hold the current
    // EX slot. Keep those controls separate so the ID hazard cone only reaches
    // the local valid token instead of the 280-bit payload CE.
    (* max_fanout = 32 *) wire executeAdvance = (stall[4]==`ADVANCE);
    wire executeSlotAdvance = (stall[3]==`ADVANCE);
    wire executeLoaded = executeSlotAdvance;

    always @ (posedge clk) begin
        if (rst) begin
            issueOperandsR <= `ISSUEOPERANDWIDTH'b0;
            issuePacketR <= `ISSUEPACKETWIDTH'b0;
        end
        else if (executeAdvance) begin
            issueOperandsR <= idToExPayload;
            issuePacketR <= executeSlotAdvance ? idToExToken : {`ISSUEPACKETWIDTH{1'b0}};
        end
    end

    wire [`ISSUEPACKETWIDTH-1:0] issuePacketRView = issuePacketR;

    wire [31:0] staticBrTarget;
    wire [31:0] dataRamAddr;
    wire [31:0] hiI, loI;
    wire [31:0] exPc, inst;
    wire [31:0] rfRdata1, rfRdata2;
    assign {
        staticBrTarget,
        dataRamAddr,
        hiI, loI,
        exPc,
        inst,
        rfRdata1,
        rfRdata2
    } = issueOperandsR;

    wire exTokenValid = issuePacketRView[`ISSUEPACKETVALIDBIT];
    wire storeRtFromMem = issuePacketRView[`ISSUEPACKETSTOREFORWARDBIT] & exTokenValid;
    wire [3:0] brKind = issuePacketRView[`ISSUEPACKETBRANCHMSB:`ISSUEPACKETBRANCHLSB];
    wire [7:0] memoryCode = issuePacketRView[`ISSUEPACKETMEMORYMSB:`ISSUEPACKETMEMORYLSB];
    wire [2:0] hiloKind = issuePacketRView[`ISSUEPACKETHILOMSB:`ISSUEPACKETHILOLSB];
    wire instMul = issuePacketRView[`ISSUEPACKETGPRMULBIT] & exTokenValid;
    wire [3:0] aluKind = issuePacketRView[`ISSUEPACKETALUMSB:`ISSUEPACKETALULSB];
    wire [1:0] src1Kind = issuePacketRView[`ISSUEPACKETSOURCE1MSB:`ISSUEPACKETSOURCE1LSB];
    wire [1:0] src2Kind = issuePacketRView[`ISSUEPACKETSOURCE2MSB:`ISSUEPACKETSOURCE2LSB];
    wire encodedMemoryResult = issuePacketRView[`ISSUEPACKETMEMORYRESULTBIT] & exTokenValid;
    wire dcLateMulResult = dcToRfBus[106];
    wire dcRfWe = dcToRfBus[37];
    wire [4:0] dcRfWaddr = dcToRfBus[36:32];
    wire [31:0] dcRfWdata = dcToRfBus[31:0];
    wire dcLateMulHitRt = dcLateMulResult & dcRfWe & |dcRfWaddr
                          & ~|(dcRfWaddr ^ inst[20:16]);
    wire lateLoadRsToken = (src1Kind == `SRC1_KIND_LATE_RF) & exTokenValid;
    wire lateLoadRtToken = encodedMemoryResult & ~|memoryCode;
    wire lateMulAddValid = lateLoadRsToken
                           & (aluKind == `ALU_KIND_ADD);
    wire lateSllValid = lateLoadRtToken
                        & (aluKind == `ALU_KIND_SLL)
                        & (src1Kind == `SRC1_KIND_SA)
                        & (src2Kind == `SRC2_KIND_RF);
    wire dataRamEn = exTokenValid & |memoryCode;
    wire dataRamWen = exTokenValid & |memoryCode[2:0];
    wire selRfRes = encodedMemoryResult & dataRamEn;
    wire [4:0] rfWaddr = issuePacketRView[`ISSUEPACKETWRITEMSB:`ISSUEPACKETWRITELSB];
    wire rfWe = issuePacketRView[`ISSUEPACKETWRITEENABLEBIT] & exTokenValid;
    wire [11:0] aluOp = (aluKind == `ALU_KIND_ADD) ? 12'b1000_0000_0000 :
                        (aluKind == `ALU_KIND_SUB) ? 12'b0100_0000_0000 :
                        (aluKind == `ALU_KIND_SLT) ? 12'b0010_0000_0000 :
                        (aluKind == `ALU_KIND_SLTU) ? 12'b0001_0000_0000 :
                        (aluKind == `ALU_KIND_AND) ? 12'b0000_1000_0000 :
                        (aluKind == `ALU_KIND_NOR) ? 12'b0000_0100_0000 :
                        (aluKind == `ALU_KIND_OR) ? 12'b0000_0010_0000 :
                        (aluKind == `ALU_KIND_XOR) ? 12'b0000_0001_0000 :
                        (aluKind == `ALU_KIND_SLL) ? 12'b0000_0000_1000 :
                        (aluKind == `ALU_KIND_SRL) ? 12'b0000_0000_0100 :
                        (aluKind == `ALU_KIND_SRA) ? 12'b0000_0000_0010 :
                        (aluKind == `ALU_KIND_LUI) ? 12'b0000_0000_0001 : 12'b0;
    wire [2:0] selAluSrc1 = (src1Kind == `SRC1_KIND_PC) ? 3'b010 :
                             (src1Kind == `SRC1_KIND_SA) ? 3'b100 : 3'b001;
    wire [3:0] selAluSrc2 = (src2Kind == `SRC2_KIND_SIGN_IMM) ? 4'b0010 :
                             (src2Kind == `SRC2_KIND_CONST_8) ? 4'b0100 :
                             (src2Kind == `SRC2_KIND_ZERO_IMM) ? 4'b1000 : 4'b0001;
    wire [11:0] bruOp = (brKind == `BR_KIND_BEQ) ? 12'b1000_0000_0000 :
                        (brKind == `BR_KIND_BNE) ? 12'b0100_0000_0000 :
                        (brKind == `BR_KIND_BGEZ) ? 12'b0010_0000_0000 :
                        (brKind == `BR_KIND_BGTZ) ? 12'b0001_0000_0000 :
                        (brKind == `BR_KIND_BLEZ) ? 12'b0000_1000_0000 :
                        (brKind == `BR_KIND_BLTZ) ? 12'b0000_0100_0000 :
                        (brKind == `BR_KIND_BLTZAL) ? 12'b0000_0010_0000 :
                        (brKind == `BR_KIND_BGEZAL) ? 12'b0000_0001_0000 :
                        (brKind == `BR_KIND_J) ? 12'b0000_0000_1000 :
                        (brKind == `BR_KIND_JR) ? 12'b0000_0000_0100 :
                        (brKind == `BR_KIND_JAL) ? 12'b0000_0000_0010 :
                        (brKind == `BR_KIND_JALR) ? 12'b0000_0000_0001 : 12'b0;

// alu
    wire [31:0] immSignExtend, immZeroExtend, saZeroExtend;
    assign immSignExtend = {{16{inst[15]}},inst[15:0]};
    assign immZeroExtend = {16'b0, inst[15:0]};
    assign saZeroExtend = {27'b0,inst[10:6]};

    // aluSrc1 (ALU源1选择器输出) 扇出~124, 是 EX前递/AGU关键路径的头部肥网;
    // 加 max_fanout 让综合就近复制该选择器、砍头部布线。功能不变。
    (* max_fanout = 32 *) wire [31:0] aluSrc1;
    wire [31:0] aluSrc2;
    wire [31:0] aluResult, exResult;
    wire [31:0] exAdjacentResult;
    wire [31:0] exRfRdata1 = rfRdata1;
    wire [31:0] exRfRdata2 = rfRdata2;

    wire memRfWe = memToRfBus[37];
    wire [4:0] memRfWaddr = memToRfBus[36:32];
    wire [31:0] memRfWdata = memToRfBus[31:0];
    wire memRsHit = memRfWe & |memRfWaddr & ~|(memRfWaddr ^ inst[25:21]);
    wire memRtHit = memRfWe & |memRfWaddr & ~|(memRfWaddr ^ inst[20:16]);
    wire lateLoadLiveRs = lateLoadRsToken & memRsHit;
    wire lateLoadLiveRt = lateLoadRtToken & memRtHit;
    wire lateLoadLive = lateLoadLiveRs | lateLoadLiveRt;
    reg [31:0] lateLoadHold;

    always @ (posedge clk) begin
        if (rst)
            lateLoadHold <= 32'b0;
        else if (lateLoadLive)
            lateLoadHold <= memRfWdata;
    end

    wire [31:0] effectiveAluRs = lateLoadLiveRs ? memRfWdata :
                                     lateLoadRsToken ? lateLoadHold : exRfRdata1;
    wire [31:0] effectiveAluRt = lateLoadLiveRt ? memRfWdata :
                                     lateLoadRtToken ? lateLoadHold : exRfRdata2;

    assign aluSrc1 = selAluSrc1[1] ? exPc :
                      selAluSrc1[2] ? saZeroExtend : exRfRdata1;

    assign aluSrc2 = selAluSrc2[1] ? immSignExtend :
                      selAluSrc2[2] ? 32'd8 :
                      selAluSrc2[3] ? immZeroExtend : exRfRdata2;
    
    aluUnit u_aluUnit(
    	.aluControl (aluOp ),
        .aluSrc1    (aluSrc1    ),
        .aluSrc2    (aluSrc2    ),
        .aluResult  (aluResult  )
    );

// load & store
    wire instLb = memoryCode[7];
    wire instLbu = memoryCode[6];
    wire instLh = memoryCode[5];
    wire instLhu = memoryCode[4];
    wire instLw = memoryCode[3];
    wire instSb = memoryCode[2];
    wire instSh = memoryCode[1];
    wire instSw = memoryCode[0];
    reg instMfhi, instMflo, instMthi, instMtlo, instMult, instMultu;
    always @* begin
        instMfhi = 1'b0;
        instMflo = 1'b0;
        instMthi = 1'b0;
        instMtlo = 1'b0;
        instMult = 1'b0;
        instMultu = 1'b0;
        if (exTokenValid) begin
            case (hiloKind)
                `HILO_KIND_MFHI: instMfhi = 1'b1;
                `HILO_KIND_MFLO: instMflo = 1'b1;
                `HILO_KIND_MTHI: instMthi = 1'b1;
                `HILO_KIND_MTLO: instMtlo = 1'b1;
                `HILO_KIND_MULT: instMult = 1'b1;
                `HILO_KIND_MULTU: instMultu = 1'b1;
                default: begin end
            endcase
        end
    end
    wire [5:0] hiloOp = {instMfhi, instMflo, instMthi, instMtlo, instMult, instMultu};

    reg [3:0] byteSel;
    wire [3:0] dataRamSel;
    wire [31:0] laneAddr = data_sram_addr;

    // 保留原译码真值表和四态 default 语义，仅删除通用模块层次。
    always @* begin
        case (laneAddr[1:0])
            2'b00: byteSel = 4'b0001;
            2'b01: byteSel = 4'b0010;
            2'b10: byteSel = 4'b0100;
            2'b11: byteSel = 4'b1000;
            default: byteSel = 4'b0000;
        endcase
    end

    assign dataRamSel = instSb | instLb | instLbu ? byteSel :
                          instSh | instLh | instLhu ? {{2{byteSel[2]}},{2{byteSel[0]}}} :
                          instSw | instLw ? 4'b1111 : 4'b0000;

    wire storeMemLive = storeRtFromMem & memRtHit;
    wire exHold = (stall[3]==`FREEZE && stall[4]==`FREEZE);
    reg [31:0] storeMemHold;
    reg storeMemHoldValid;

    // MEM live值仅在store进入EX后的首拍存在。数据在live拍提前捕获，使32位
    // 数据寄存器的CE不再依赖全局stall；valid仍只在EX真实冻结时置位，保持
    // BaseRAM多拍写期间的资格和生命周期不变。
    always @ (posedge clk) begin
        if (rst) begin
            storeMemHold <= 32'b0;
        end
        else if (storeMemLive & ~storeMemHoldValid) begin
            storeMemHold <= memRfWdata;
        end
    end

    always @ (posedge clk) begin
        if (rst) begin
            storeMemHoldValid <= 1'b0;
        end
        else if (executeAdvance) begin
            storeMemHoldValid <= 1'b0;
        end
        else if (exHold & storeMemLive & ~storeMemHoldValid) begin
            storeMemHoldValid <= 1'b1;
        end
    end

    wire [31:0] storeData = dcLateMulHitRt ? dcRfWdata :
                            storeMemHoldValid ? storeMemHold :
                            storeMemLive ? memRfWdata : exRfRdata2;

    assign data_sram_en     = dataRamEn;
    assign data_sram_wen    = {4{dataRamWen}}&dataRamSel;
    assign data_sram_addr   = dataRamAddr;
    assign data_sram_wdata  = instSb ? {4{storeData[7:0]}} :
                              instSh ? {2{storeData[15:0]}} :
                            /*inst_sw*/ storeData;

// mul & div

    wire hiWe, loWe;
    wire [31:0] hiO, loO;
    wire [`HILOPAIRDWIDTH-1:0] hiloBus;
    wire opMul;              // opDiv 随除法器剥离去掉
    wire [63:0] mulResult;   // divResult 随除法器剥离去掉

    assign opMul = instMult | instMultu | instMul;
    // DIV 剥离(初赛不需要 div/divu, 决赛恢复见 docs/div_strip_restore.md): opDiv 及整个除法器注释掉
    // assign opDiv = instDiv | instDivu;

    // MUL part
    // ID->EX 接受沿同时锁存 Booth 输入；下一拍 Wallace Stage1 入寄存器。
    // CE 只使用级间接受使能，不再串 ID 乘法译码；乘法结果有效性仍由随流水
    // 传递的 opMul 元数据控制。非乘法接受拍改写输入寄存器不影响体系结构状态。
    // EX 分支纠正沿，当前 ID 槽是体系结构延迟槽，仍与普通指令一样进入 EX；
    // 更年轻的 IC/IF 错误路径由现有 brBus 冲刷。
    wire idMulLaunchA = boothCaptureAdvanceA;
    wire idMulLaunchB = boothCaptureAdvanceB;
    wire currentExMulBypassWe = exTokenValid & rfWe & ~instMul & ~selRfRes
                                   & ~lateSllValid & ~lateMulAddValid;
    wire currentExHitMulRs = currentExMulBypassWe & |rfWaddr &
        ~|(rfWaddr ^ idToExPayload[`ISSUEOPERANDINSTRUCTIONLSB+25:`ISSUEOPERANDINSTRUCTIONLSB+21]);
    wire currentExHitMulRt = currentExMulBypassWe & |rfWaddr &
        ~|(rfWaddr ^ idToExPayload[`ISSUEOPERANDINSTRUCTIONLSB+20:`ISSUEOPERANDINSTRUCTIONLSB+16]);
    wire [31:0] mulLaunchOperand1 = currentExHitMulRs ? exAdjacentResult : idMulOperand1;
    wire [31:0] mulLaunchOperand2 = currentExHitMulRt ? exAdjacentResult : idMulOperand2;

    boothMul u_boothMul(
        .clk        (clk                 ),
        .resetn     (~rst                ),
        .inEnA      (idMulLaunchA        ),
        .inEnB      (idMulLaunchB        ),
        .mulSigned (idMulSigned         ),
        .ina        (mulLaunchOperand1  ),
        .inb        (mulLaunchOperand2  ),
        .result     (mulResult          )
    );
    assign mulResultToDc = mulResult;

    // DIV part —— 除法器已整段剥离(注释掉), 决赛恢复见 docs/div_strip_restore.md
    /* ===== DIV 剥离: seqDiv 实例 + 握手 FSM + 声明 整段注释 =====
    wire divReadyI;
    reg stallreqForDiv;


    reg [31:0] divOpdata1O;
    reg [31:0] divOpdata2O;
    reg divStartO;
    reg signedDivO;

    seqDiv u_seqDiv(
        .rst          (rst          ),
        .clk          (clk          ),
        .signedDivI (signedDivO ),
        .opdata1I    (divOpdata1O    ),
        .opdata2I    (divOpdata2O    ),
        .startI      (divStartO      ),
        .annulI      (1'b0      ),
        .resultO     (divResult     ),
        .readyO      (divReadyI      )
    );

    always @ (*) begin
        if (rst) begin
            stallreqForDiv = `RUN;
            divOpdata1O = `WORD_ZERO;
            divOpdata2O = `WORD_ZERO;
            divStartO = `DIV_NOGO;
            signedDivO = 1'b0;
        end
        else begin
            stallreqForDiv = `RUN;
            divOpdata1O = `WORD_ZERO;
            divOpdata2O = `WORD_ZERO;
            divStartO = `DIV_NOGO;
            signedDivO = 1'b0;
            case ({instDiv,instDivu})
                2'b10:begin
                    if (divReadyI == `DIV_NRDY) begin
                        divOpdata1O = rfRdata1;
                        divOpdata2O = rfRdata2;
                        divStartO = `DIV_GO;
                        signedDivO = 1'b1;
                        stallreqForDiv = `HALT;
                    end
                    else if (divReadyI == `DIV_RDY) begin
                        divOpdata1O = rfRdata1;
                        divOpdata2O = rfRdata2;
                        divStartO = `DIV_NOGO;
                        signedDivO = 1'b1;
                        stallreqForDiv = `RUN;
                    end
                    else begin
                        divOpdata1O = `WORD_ZERO;
                        divOpdata2O = `WORD_ZERO;
                        divStartO = `DIV_NOGO;
                        signedDivO = 1'b0;
                        stallreqForDiv = `RUN;
                    end
                end
                2'b01:begin
                    if (divReadyI == `DIV_NRDY) begin
                        divOpdata1O = rfRdata1;
                        divOpdata2O = rfRdata2;
                        divStartO = `DIV_GO;
                        signedDivO = 1'b0;
                        stallreqForDiv = `HALT;
                    end
                    else if (divReadyI == `DIV_RDY) begin
                        divOpdata1O = rfRdata1;
                        divOpdata2O = rfRdata2;
                        divStartO = `DIV_NOGO;
                        signedDivO = 1'b0;
                        stallreqForDiv = `RUN;
                    end
                    else begin
                        divOpdata1O = `WORD_ZERO;
                        divOpdata2O = `WORD_ZERO;
                        divStartO = `DIV_NOGO;
                        signedDivO = 1'b0;
                        stallreqForDiv = `RUN;
                    end
                end
                default:begin
                end
            endcase
        end
    end
    ===== DIV 剥离结束 ===== */

    // mult/multu 的 HI/LO 数据在 DC→MEM 边界与 mulResult 晚绑定；EX 只保留
    // mthi/mtlo 这类当拍已就绪的直接写入，避免把旧的 Stage2 结果提前标成有效。
    assign hiWe = instMthi;
    assign loWe = instMtlo;

    assign hiO = instMthi ? exRfRdata1 : 32'b0;
    assign loO = instMtlo ? exRfRdata1 : 32'b0;

    assign hiloBus = {
        hiWe, hiO,
        loWe, loO
    };

    assign executeInterlock = 1'b0;   // 乘法可连续发射；真实消费者依赖由 ID interlock 处理

// bru (延迟槽模式已删, 分支预测为唯一模式)
    // 分支在 EX 解析, 与预测比对产生纠正 brBus
    // BTB 写侧只处理预测纠正事件；实际方向单独提供给 not-taken 失效。
    assign exBrValid = brBus[32];

    branchUnit u_branchUnit(
        .pc             (exPc       ),
        .inst           (inst        ),
        .staticBrTarget (staticBrTarget),
        .rdata1         (exRfRdata1   ),
        .rdata2         (exRfRdata2   ),
        .bruOp         (bruOp      ),
        .brBus         (brBus      ),
        .realBrE       (exBrTaken ),
        .bpToExBus   (bpToExBus),
        .brIndirect  (exBrIndirect)
    );


// output

    wire [31:0] lateLogicSrc2 = (src2Kind == `SRC2_KIND_ZERO_IMM)
                                ? immZeroExtend : effectiveAluRt;
    wire [31:0] lateLogicResult = (aluKind == `ALU_KIND_AND) ? effectiveAluRs & lateLogicSrc2 :
                                  (aluKind == `ALU_KIND_NOR) ? ~(effectiveAluRs | lateLogicSrc2) :
                                  (aluKind == `ALU_KIND_OR)  ? effectiveAluRs | lateLogicSrc2 :
                                                               effectiveAluRs ^ lateLogicSrc2;
    wire lateLogicKind = (aluKind == `ALU_KIND_AND)
                         | (aluKind == `ALU_KIND_NOR)
                         | (aluKind == `ALU_KIND_OR)
                         | (aluKind == `ALU_KIND_XOR);
    wire lateLogicValid = (lateLoadRsToken | lateLoadRtToken) & lateLogicKind;
    wire [31:0] lateSllResult = effectiveAluRt << saZeroExtend[4:0];
    wire lateAluResult = (lateLogicValid | lateSllValid) & exTokenValid;
    wire [31:0] lateAluValue = lateSllValid ? lateSllResult : lateLogicResult;
    assign exResult = lateMulAddValid ? (effectiveAluRs + aluSrc2) :
                     lateAluResult ? lateAluValue :
                     instMflo ? loI
                     : instMfhi ? hiI
                     : instMul ? mulResult[31:0]
                     : aluResult;
    assign exAdjacentResult = lateAluResult ? lateAluValue
                                      : instMflo ? loI
                                      : instMfhi ? hiI
                                      : aluResult;

    wire exIsLoad;
    wire exIsStore;
    wire addrInBase;
    assign addrInBase = ~|((data_sram_addr & `CONF_ADDR_MASK) ^ `CONF_ADDR_INST);
    assign exIsLoad = instLw | instLh | instLhu | instLb | instLbu;
    assign exIsStore = instSw | instSh | instSb;

    assign exToDcPayload = {exPc, exResult};
    assign exToDcToken = {
        exTokenValid,
        opMul & exTokenValid,
        lateMulAddValid,
        memoryCode,
        hiloBus,
        dataRamSel,
        selRfRes,
        rfWe,
        rfWaddr
    };

    assign exToRfBus = {
        instMult | instMultu,
        instMul,
        lateMulAddValid,
        lateSllValid,
        exIsLoad,
        hiloBus,
        rfWe,
        rfWaddr,
        exAdjacentResult
    };

endmodule

