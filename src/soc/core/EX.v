`include "lib/core_defs.vh"
`include "lib/control_token.vh"
`define CONF_ADDR_INST 32'h8000_0000
`define CONF_ADDR_DATA 32'h8040_0000
`define CONF_ADDR_MASK 32'hffc0_0000
module EX(
    input wire clk,
    input wire rst,

    input wire [`HOLDMASKWIDTH-1:0] stall,
    output wire executeInterlock,
    output wire [`REDIRECTWIDTH-1:0] brBus,
    output wire exBrIndirect,
    output wire exBrValid,
    output wire exBrTaken,
    input wire [`REDIRECTWIDTH-1:0] bpToExBus,

    input wire [`ISSUEOPERANDWIDTH-1:0] idToExPayload,
    input wire [`ISSUEPACKETWIDTH-1:0] idToExToken,
    input wire idMulValid,
    input wire idMulSigned,
    input wire [`MEMORYBYPASSWIDTH-1:0] memToRfBus,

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




    (* max_fanout = 32 *) wire executeAdvance = (stall[4]==`ADVANCE);
    wire executeSlotAdvance = (stall[3]==`ADVANCE);
    (* max_fanout = 32 *) wire multiplyAdvance = (stall[3]==`ADVANCE);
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
    wire dataRamEn = exTokenValid & |memoryCode;
    wire dataRamWen = exTokenValid & |memoryCode[2:0];
    wire selRfRes = issuePacketRView[`ISSUEPACKETMEMORYRESULTBIT] & exTokenValid;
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


    wire [31:0] immSignExtend, immZeroExtend, saZeroExtend;
    assign immSignExtend = {{16{inst[15]}},inst[15:0]};
    assign immZeroExtend = {16'b0, inst[15:0]};
    assign saZeroExtend = {27'b0,inst[10:6]};



    (* max_fanout = 32 *) wire [31:0] aluSrc1;
    wire [31:0] aluSrc2;
    wire [31:0] aluResult, exResult;
    wire [31:0] exRfRdata1 = rfRdata1;
    wire [31:0] exRfRdata2 = rfRdata2;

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

    wire memRfWe = memToRfBus[37];
    wire [4:0] memRfWaddr = memToRfBus[36:32];
    wire [31:0] memRfWdata = memToRfBus[31:0];
    wire memRtHit = memRfWe & |memRfWaddr & ~|(memRfWaddr ^ inst[20:16]);
    wire storeMemLive = storeRtFromMem & memRtHit;
    reg [31:0] storeMemHold;
    reg storeMemHoldValid;
    wire exHold = (stall[3]==`FREEZE && stall[4]==`FREEZE);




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

    wire [31:0] storeData = storeMemHoldValid ? storeMemHold :
                            storeMemLive ? memRfWdata : exRfRdata2;

    assign data_sram_en     = dataRamEn;
    assign data_sram_wen    = {4{dataRamWen}}&dataRamSel;
    assign data_sram_addr   = dataRamAddr;
    assign data_sram_wdata  = instSb ? {4{storeData[7:0]}} :
                              instSh ? {2{storeData[15:0]}} :
                                        storeData;



    wire hiWe, loWe;
    wire [31:0] hiO, loO;
    wire [`HILOPAIRDWIDTH-1:0] hiloBus;
    wire opMul;
    wire [63:0] mulResult;

    assign opMul = instMult | instMultu | instMul;






    wire idMulLaunch = multiplyAdvance;
    wire currentExMulBypassWe = exTokenValid & rfWe & ~instMul & ~selRfRes;
    wire currentExHitMulRs = currentExMulBypassWe & |rfWaddr &
        ~|(rfWaddr ^ idToExPayload[`ISSUEOPERANDINSTRUCTIONLSB+25:`ISSUEOPERANDINSTRUCTIONLSB+21]);
    wire currentExHitMulRt = currentExMulBypassWe & |rfWaddr &
        ~|(rfWaddr ^ idToExPayload[`ISSUEOPERANDINSTRUCTIONLSB+20:`ISSUEOPERANDINSTRUCTIONLSB+16]);
    wire [31:0] mulLaunchOperand1 = currentExHitMulRs ? exResult :
        idToExPayload[`ISSUEOPERANDSOURCE1MSB:`ISSUEOPERANDSOURCE1LSB];
    wire [31:0] mulLaunchOperand2 = currentExHitMulRt ? exResult :
        idToExPayload[`ISSUEOPERANDSOURCE2MSB:`ISSUEOPERANDSOURCE2LSB];

    boothMul u_boothMul(
        .clk        (clk                 ),
        .resetn     (~rst                ),
        .inEn       (idMulLaunch         ),
        .mulSigned (idMulSigned         ),
        .ina        (mulLaunchOperand1  ),
        .inb        (mulLaunchOperand2  ),
        .result     (mulResult          )
    );
    assign mulResultToDc = mulResult;



    assign hiWe = instMthi;
    assign loWe = instMtlo;

    assign hiO = instMthi ? exRfRdata1 : 32'b0;
    assign loO = instMtlo ? exRfRdata1 : 32'b0;

    assign hiloBus = {
        hiWe, hiO,
        loWe, loO
    };

    assign executeInterlock = 1'b0;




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




    assign exResult = instMflo ? loI 
                     : instMfhi ? hiI
                     : instMul ? mulResult[31:0]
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
        addrInBase & exTokenValid,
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
        addrInBase,
        exIsStore,
        exIsLoad,
        hiloBus,
        rfWe,
        rfWaddr,
        exResult
    };

endmodule

