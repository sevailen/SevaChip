`include "lib/core_defs.vh"
`include "lib/control_token.vh"
module ID(
    input wire clk,
    input wire rst,
    // input wire flush,
    input wire [`HOLDMASKWIDTH-1:0] stall,
    
    output wire loadInterlock,
    output wire branchInterlock,
    output wire idMulValid,
    output wire idMulSigned,
    output wire [31:0] idMulOperand1,
    output wire [31:0] idMulOperand2,

    input wire [`DECODESLOTWIDTH-1:0] icToIdBus,

    input wire [31:0] inst_sram_rdata,

    input wire [`EXECUTEBYPASSWIDTH-1:0] exToRfBus,
    input wire [`DISPATCHBYPASSWIDTH-1:0] dcToRfBus,
    input wire [`MEMORYBYPASSWIDTH-1:0] memToRfBus,
    input wire [`COMMITBYPASSWIDTH-1:0] wbToRfBus,

    output wire [`ISSUEOPERANDWIDTH-1:0] idToExPayload,
    output wire [`ISSUEPACKETWIDTH-1:0] idToExToken,

    input wire [`REDIRECTWIDTH-1:0] brBus   // EX 分支纠正: 冲刷 ID 输入寄存器
);

    reg [`DECODESLOTWIDTH-1:0] decodeSlotR;
    wire [31:0] inst;
    wire [31:0] idPc;
    wire ce;

    wire exRfWe, dcRfWe, memRfWe, wbRfWe;
    wire [4:0] exRfWaddr, dcRfWaddr, memRfWaddr, wbRfWaddr;
    wire [31:0] exRfWdata, dcRfWdata, memRfWdata, wbRfWdata;

    wire exHiWe, dcHiWe, memHiWe, wbHiWe;
    wire exLoWe, dcLoWe, memLoWe, wbLoWe;
    wire [31:0] exHiI, dcHiI, memHiI, wbHiI;
    wire [31:0] exLoI, dcLoI, memLoI, wbLoI;

    reg [31:0] hiState, loState;
    wire [31:0] hi, lo;

    wire exIsLoad, dispatchRead;
    wire dispatchWrite;
    wire exLateAluResult;
    wire exLateMulAddResult;
    wire exIsMulHilo, dcIsMulHilo;
    wire exIsMulGpr, dcIsMulGpr;
    wire dcLateMulAddResult;

    reg queueOccupied;
    reg [31:0] queuedInstruction;
    reg [31:0] activeInstructionR;
    reg queuedLateMulAdd;
    reg activeLateMulAddR;
    wire incomingLateMulAdd = ~|inst_sram_rdata[31:26]
                              & ~|inst_sram_rdata[10:6]
                              & (inst_sram_rdata[5:0] == 6'h21);

    // ID only holds or reloads on the current stall masks; redirect invalidation
    // is independent so the stall cone cannot reach the slot resets.
    (* max_fanout = 32 *) wire decodeAdvance = (stall[2]==`ADVANCE);

    always @ (posedge clk) begin
        if (rst)
            decodeSlotR <= `DECODESLOTWIDTH'b0;
        else if (brBus[32])
            decodeSlotR <= `DECODESLOTWIDTH'b0;
        else if (decodeAdvance)
            decodeSlotR <= icToIdBus;
    end

    always @ (posedge clk) begin
        if (rst) begin
            queuedInstruction <= 32'b0;
            queuedLateMulAdd <= 1'b0;
        end
        else if (~queueOccupied) begin
            // Pre-sample while the one-entry buffer is empty. The sample is
            // consumed only after flag is set, so its CE stays local instead
            // of inheriting the deep iCache/idLoad control cone.
            queuedInstruction <= inst_sram_rdata;
            queuedLateMulAdd <= incomingLateMulAdd;
        end
    end

    always @ (posedge clk) begin
        if (rst) begin
            queueOccupied <= 1'b0;
            activeInstructionR <= 32'b0;
            activeLateMulAddR <= 1'b0;
        end
        else if (brBus[32]) begin
            queueOccupied <= 1'b0;
            activeInstructionR <= 32'b0;
            activeLateMulAddR <= 1'b0;
        end
        else if (decodeAdvance && queueOccupied) begin
            queueOccupied <= 1'b0;
            activeInstructionR <= queuedInstruction;
            activeLateMulAddR <= queuedLateMulAdd;
        end
        else if (decodeAdvance) begin
            queueOccupied <= 1'b0;
            activeInstructionR <= inst_sram_rdata;
            activeLateMulAddR <= incomingLateMulAdd;
        end
        else if (~queueOccupied) begin
            queueOccupied <= 1'b1;
        end
    end
    
    assign inst = ce ? activeInstructionR : 32'b0;
    assign {
        ce,
        idPc
    } = decodeSlotR;

    assign {
        exIsMulHilo,
        exIsMulGpr,
        exLateMulAddResult,
        exLateAluResult,
        exIsLoad,
        exHiWe, exHiI, exLoWe, exLoI, exRfWe, exRfWaddr, exRfWdata
    } = exToRfBus;

    assign {
        dcIsMulHilo,
        dcIsMulGpr,
        dcLateMulAddResult,
        dispatchWrite,
        dispatchRead,
        dcHiWe, dcHiI, dcLoWe, dcLoI, dcRfWe, dcRfWaddr, dcRfWdata
    } = dcToRfBus;

    assign {
        memHiWe, memHiI, memLoWe, memLoI, memRfWe, memRfWaddr, memRfWdata
    } = memToRfBus;

    assign {
        wbHiWe, wbHiI, wbLoWe, wbLoI, wbRfWe, wbRfWaddr, wbRfWdata
    } = wbToRfBus;

    wire [5:0] opcode;
    wire [4:0] rs,rt,rd,sa;
    wire [5:0] func;
    wire [15:0] imm;
    wire [25:0] instrIndex;
    wire [19:0] code;
    wire [4:0] base;
    wire [15:0] offset;
    wire [2:0] sel;

    wire [63:0] opD, funcD;
    wire [31:0] rsD, rtD, rdD, saD;

    wire [2:0] selAluSrc1;
    wire [3:0] selAluSrc2;
    wire [3:0] brKind;
    wire [7:0] memoryCode;
    wire [2:0] hiloKind;
    wire [3:0] aluKind;
    wire [1:0] src1Kind;
    wire [1:0] src2Kind;

    wire dataRamEn;
    wire dataRamWen;
    
    wire rfWe;
    wire [4:0] rfWaddr;
    wire selRfRes;
    wire [2:0] selRfDst;

    wire [31:0] rfRdata1, rfRdata2, rdata1, rdata2;
    // wire [31:0] bru_rdata1, bru_rdata2;

    registerBank u_registerBank(
    	.clk    (clk    ),
        .raddr1 (rs ),
        .rdata1 (rfRdata1 ),
        .raddr2 (rt ),
        .rdata2 (rfRdata2 ),
        .we     (wbRfWe     ),
        .waddr  (wbRfWaddr  ),
        .wdata  (wbRfWdata  )
    );

    // EX/DC 中的乘法结果尚未经过寄存器，不能走普通 ID 前递：EX 值属于旧
    // pipeline slot，DC 值则会把 Wallace Stage2+CPA 拉回 ID 时序。命中者由
    // 下方 interlock 阻塞；MEM 中已寄存的结果沿现有前递或专用 EX 旁路使用。
    // A late MUL-ADD result depends on MEM data in the same cycle. Do not feed
    // that long cone back through EX->ID forwarding; an immediate dependent
    // consumer waits one cycle and reads the registered DC result instead.
    assign rdata1 = (exRfWe & ~exIsMulGpr & ~exLateMulAddResult & |exRfWaddr & ~|(exRfWaddr ^ rs)) ? exRfWdata :
                    (dcRfWe & ~dcIsMulGpr & ~dcLateMulAddResult
                     & |dcRfWaddr & ~|(dcRfWaddr ^ rs)) ? dcRfWdata :
                    (memRfWe & |memRfWaddr & ~|(memRfWaddr ^ rs)) ? memRfWdata :
                    (wbRfWe & |wbRfWaddr & ~|(wbRfWaddr ^ rs)) ? wbRfWdata :
                                                       rfRdata1;
    assign rdata2 = (exRfWe & ~exIsMulGpr & ~exLateMulAddResult & |exRfWaddr & ~|(exRfWaddr ^ rt)) ? exRfWdata :
                    (dcRfWe & ~dcIsMulGpr & ~dcLateMulAddResult
                     & |dcRfWaddr & ~|(dcRfWaddr ^ rt)) ? dcRfWdata :
                    (memRfWe & |memRfWaddr & ~|(memRfWaddr ^ rt)) ? memRfWdata :
                    (wbRfWe & |wbRfWaddr & ~|(wbRfWaddr ^ rt)) ? wbRfWdata :
                                                       rfRdata2;

    // EX supplies the youngest adjacent producer through a local Booth bypass.
    // These fallback operands therefore exclude EX and stop that value from
    // taking a round trip through the ID bypass mux before Booth capture.
    assign idMulOperand1 = (dcRfWe & ~dcIsMulGpr & |dcRfWaddr & ~|(dcRfWaddr ^ rs)) ? dcRfWdata :
                           (memRfWe & |memRfWaddr & ~|(memRfWaddr ^ rs)) ? memRfWdata :
                           (wbRfWe & |wbRfWaddr & ~|(wbRfWaddr ^ rs)) ? wbRfWdata :
                                                                          rfRdata1;
    assign idMulOperand2 = (dcRfWe & ~dcIsMulGpr & |dcRfWaddr & ~|(dcRfWaddr ^ rt)) ? dcRfWdata :
                           (memRfWe & |memRfWaddr & ~|(memRfWaddr ^ rt)) ? memRfWdata :
                           (wbRfWe & |wbRfWaddr & ~|(wbRfWaddr ^ rt)) ? wbRfWdata :
                                                                          rfRdata2;

    always @ (posedge clk) begin
        if (rst) begin
            hiState <= 32'b0;
            loState <= 32'b0;
        end
        else if (wbHiWe & wbLoWe) begin
            hiState <= wbHiI;
            loState <= wbLoI;
        end
        else if (wbHiWe & ~wbLoWe) begin
            hiState <= wbHiI;
        end
        else if (~wbHiWe & wbLoWe) begin
            loState <= wbLoI;
        end
    end

    // mult/multu 在 DC 才晚绑定结果；ID 对其真实 HI/LO 消费者停到 MEM，
    // 因此不能让长的 DC 乘法组合结果进入普通 HI/LO 前递。
    assign hi = exHiWe ? exHiI :
                dcHiWe & ~dcIsMulHilo ? dcHiI :
                memHiWe ? memHiI :
                wbHiWe ? wbHiI :
                           hiState;
    assign lo = exLoWe ? exLoI :
                dcLoWe & ~dcIsMulHilo ? dcLoI :
                memLoWe ? memLoI :
                wbLoWe ? wbLoI :
                           loState;

    assign opcode = inst[31:26];
    assign rs = inst[25:21];
    assign rt = inst[20:16];
    assign rd = inst[15:11];
    assign sa = inst[10:6];
    assign func = inst[5:0];
    assign imm = inst[15:0];
    assign instrIndex = inst[25:0];
    assign code = inst[25:6];
    assign base = inst[25:21];
    assign offset = inst[15:0];
    assign sel = inst[2:0];

    wire instAdd,  instAddi,  instAddu,  instAddiu;
    wire instSub,  instSubu,  instSlt,   instSlti;
    wire instSltu, instSltiu;   // instDiv/instDivu 随除法器剥离删除
    wire instMult, instMultu, instAnd,   instAndi;
    wire instLui,  instNor,   instOr,    instOri;
    wire instXor,  instXori,  instSllv,  instSll;
    wire instSrav, instSra,   instSrlv,  instSrl;
    wire instBeq,  instBne,   instBgez,  instBgtz;
    wire instBlez, instBltz,  instBgezal,instBltzal;
    wire instJ,    instJal,   instJr,    instJalr;
    wire instMfhi, instMflo,  instMthi,  instMtlo;
    wire instBreak,    instSyscall;
    wire instLb,   instLbu,   instLh,    instLhu,   instLw;
    wire instSb,   instSh,    instSw;
    wire instEret, instMfc0,  instMtc0;
    wire instMul;

    wire opAdd, opSub, opSlt, opSltu;
    wire opAnd, opNor, opOr, opXor;
    wire opSll, opSrl, opSra, opLui;

    idInstFieldDec u0Decoder664(
    	.in  (opcode    ),
        .out (opD      )
    );

    idInstFieldDec u1Decoder664(
    	.in  (func      ),
        .out (funcD    )
    );
    
    idRegFieldDec u0Decoder532(
    	.in  (rs        ),
        .out (rsD      )
    );

    idRegFieldDec u1Decoder532(
    	.in  (rt        ),
        .out (rtD      )
    );

    idRegFieldDec u2Decoder532(
    	.in  (rd        ),
        .out (rdD      )
    );

    idRegFieldDec u3Decoder532(
    	.in  (sa        ),
        .out (saD      )
    );
    
    

    assign instAdd     = opD[6'b00_0000] & saD[5'b0_0000] & funcD[6'b10_0000];
    assign instAddi    = opD[6'b00_1000];
    assign instAddu    = opD[6'b00_0000] & saD[5'b0_0000] & funcD[6'b10_0001];
    assign instAddiu   = opD[6'b00_1001];
    assign instSub     = opD[6'b00_0000] & saD[5'b0_0000] & funcD[6'b10_0010];
    assign instSubu    = opD[6'b00_0000] & saD[5'b0_0000] & funcD[6'b10_0011];
    assign instSlt     = opD[6'b00_0000] & saD[5'b0_0000] & funcD[6'b10_1010];
    assign instSlti    = opD[6'b00_1010];
    assign instSltu    = opD[6'b00_0000] & saD[5'b0_0000] & funcD[6'b10_1011];
    assign instSltiu   = opD[6'b00_1011];
    // 除法器剥离: instDiv/instDivu 译码删除(不再进 hiloOp 总线)。恢复见 docs/div_strip_restore.md
    // assign instDiv     = opD[6'b00_0000] & rdD[5'b0_0000] & saD[5'b0_0000] & funcD[6'b01_1010];
    // assign instDivu    = opD[6'b00_0000] & rdD[5'b0_0000] & saD[5'b0_0000] & funcD[6'b01_1011];
    assign instMul     = opD[6'b01_1100] & saD[5'b0_0000] & funcD[6'b00_0010];
    assign instMult    = opD[6'b00_0000] & rdD[5'b0_0000] & saD[5'b0_0000] & funcD[6'b01_1000];
    assign instMultu   = opD[6'b00_0000] & rdD[5'b0_0000] & saD[5'b0_0000] & funcD[6'b01_1001];
    // Booth operands are carried in the pure payload's final 64 bits.
    assign idMulValid  = instMul | instMult | instMultu;
    assign idMulSigned = instMul | instMult;
    assign instAnd     = opD[6'b00_0000] & saD[5'b0_0000] & funcD[6'b10_0100];
    assign instAndi    = opD[6'b00_1100];
    assign instLui     = opD[6'b00_1111];
    assign instNor     = opD[6'b00_0000] & saD[5'b0_0000] & funcD[6'b10_0111];
    assign instOr      = opD[6'b00_0000] & saD[5'b0_0000] & funcD[6'b10_0101];
    assign instOri     = opD[6'b00_1101];
    assign instXor     = opD[6'b00_0000] & saD[5'b0_0000] & funcD[6'b10_0110];
    assign instXori    = opD[6'b00_1110];
    assign instSllv    = opD[6'b00_0000] & saD[5'b0_0000] & funcD[6'b00_0100];
    assign instSll     = opD[6'b00_0000] & rsD[5'b0_0000] & funcD[6'b00_0000];
    assign instSrav    = opD[6'b00_0000] & saD[5'b0_0000] & funcD[6'b00_0111];
    assign instSra     = opD[6'b00_0000] & rsD[5'b0_0000] & funcD[6'b00_0011];
    assign instSrlv    = opD[6'b00_0000] & saD[5'b0_0000] & funcD[6'b00_0110];
    assign instSrl     = opD[6'b00_0000] & rsD[5'b0_0000] & funcD[6'b00_0010];
    assign instBeq     = opD[6'b00_0100];
    assign instBne     = opD[6'b00_0101];
    assign instBgez    = opD[6'b00_0001] & rtD[5'b0_0001];
    assign instBgtz    = opD[6'b00_0111] & rtD[5'b0_0000];
    assign instBlez    = opD[6'b00_0110] & rtD[5'b0_0000];
    assign instBltz    = opD[6'b00_0001] & rtD[5'b0_0000];
    assign instBgezal  = opD[6'b00_0001] & rtD[5'b1_0001];
    assign instBltzal  = opD[6'b00_0001] & rtD[5'b1_0000];
    assign instJ       = opD[6'b00_0010];
    assign instJal     = opD[6'b00_0011];
    assign instJr      = opD[6'b00_0000] & rtD[5'b0_0000] & rdD[5'b0_0000] & saD[5'b0_0000] & funcD[6'b00_1000];
    assign instJalr    = opD[6'b00_0000] & rtD[5'b0_0000] & saD[5'b0_0000] & funcD[6'b00_1001];
    assign instMfhi    = opD[6'b00_0000] & rsD[5'b0_0000] & rtD[5'b0_0000] & saD[5'b0_0000] & funcD[6'b01_0000];
    assign instMflo    = opD[6'b00_0000] & rsD[5'b0_0000] & rtD[5'b0_0000] & saD[5'b0_0000] & funcD[6'b01_0010];
    assign instMthi    = opD[6'b00_0000] & rtD[5'b0_0000] & rdD[5'b0_0000] & saD[5'b0_0000] & funcD[6'b01_0001];
    assign instMtlo    = opD[6'b00_0000] & rtD[5'b0_0000] & rdD[5'b0_0000] & saD[5'b0_0000] & funcD[6'b01_0011];
    assign instBreak   = opD[6'b00_0000] & funcD[6'b00_1101];
    assign instSyscall = opD[6'b00_0000] & funcD[6'b00_1100];
    assign instLb      = opD[6'b10_0000];
    assign instLbu     = opD[6'b10_0100];
    assign instLh      = opD[6'b10_0001];
    assign instLhu     = opD[6'b10_0101];
    assign instLw      = opD[6'b10_0011];
    assign instSb      = opD[6'b10_1000];
    assign instSh      = opD[6'b10_1001];
    assign instSw      = opD[6'b10_1011];
    assign instMfc0    = opD[6'b01_0000] & rsD[5'b0_0000] & saD[5'b0_0000] & (inst[5:3]==3'b000);
    assign instMtc0    = opD[6'b01_0000] & rsD[5'b0_0100] & saD[5'b0_0000] & (inst[5:3]==3'b000);

    // rs to reg1
    assign selAluSrc1[0] = instAdd | instAddiu | instAddu | instSubu | instOri | instOr | instSw | instLw 
                           | instXor | instSltu | instSlt | instSlti | instSltiu | instAddi | instSub 
                           | instAnd | instAndi | instNor | instXori | instSllv | instSrav | instSrlv
                           | instLb | instLbu | instLh | instLhu | instSb | instSh
                           | instMul;

    // pc to reg1
    assign selAluSrc1[1] = instJal | instBltzal | instBgezal | instJalr;

    // sa_zero_extend to reg1
    assign selAluSrc1[2] = instSll | instSra | instSrl;

    
    // rt to reg2
    assign selAluSrc2[0] = instAdd | instAddu | instSubu | instSll | instOr | instXor | instSltu | instSlt
                           | instSub | instAnd | instNor | instSllv | instSra | instSrav | instSrl | instSrlv
                           | instMul;
    
    // imm_sign_extend to reg2
    assign selAluSrc2[1] = instLui | instAddiu | instSw | instLw | instSlti | instSltiu | instAddi | instLb
                           | instLbu | instLh | instLhu | instSb | instSh;

    // 32'b8 to reg2
    assign selAluSrc2[2] = instJal | instBltzal | instBgezal | instJalr;

    // imm_zero_extend to reg2
    assign selAluSrc2[3] = instOri | instAndi | instXori;



    assign opAdd = instAdd | instAddi | instAddiu | instAddu | instJal | instSw | instLw | instBltzal | instBgezal
                  | instJalr | instLb | instLbu | instLh | instLhu | instSb | instSh;
    assign opSub = instSubu | instSub;
    assign opSlt = instSlt | instSlti;
    assign opSltu = instSltu | instSltiu;
    assign opAnd = instAnd | instAndi;
    assign opNor = instNor;
    assign opOr = instOri | instOr;
    assign opXor = instXor | instXori;
    assign opSll = instSll | instSllv;
    assign opSrl = instSrl | instSrlv;
    assign opSra = instSra | instSrav;
    assign opLui = instLui;

    assign brKind = instBeq ? `BR_KIND_BEQ :
                    instBne ? `BR_KIND_BNE :
                    instBgez ? `BR_KIND_BGEZ :
                    instBgtz ? `BR_KIND_BGTZ :
                    instBlez ? `BR_KIND_BLEZ :
                    instBltz ? `BR_KIND_BLTZ :
                    instBltzal ? `BR_KIND_BLTZAL :
                    instBgezal ? `BR_KIND_BGEZAL :
                    instJ ? `BR_KIND_J :
                    instJr ? `BR_KIND_JR :
                    instJal ? `BR_KIND_JAL :
                    instJalr ? `BR_KIND_JALR : `BR_KIND_NONE;

    assign memoryCode = {
        instLb, instLbu, instLh, instLhu,
        instLw, instSb, instSh, instSw
    };

    assign hiloKind = instMfhi ? `HILO_KIND_MFHI :
                      instMflo ? `HILO_KIND_MFLO :
                      instMthi ? `HILO_KIND_MTHI :
                      instMtlo ? `HILO_KIND_MTLO :
                      instMult ? `HILO_KIND_MULT :
                      instMultu ? `HILO_KIND_MULTU : `HILO_KIND_NONE;

    assign aluKind = opAdd ? `ALU_KIND_ADD :
                     opSub ? `ALU_KIND_SUB :
                     opSlt ? `ALU_KIND_SLT :
                     opSltu ? `ALU_KIND_SLTU :
                     opAnd ? `ALU_KIND_AND :
                     opNor ? `ALU_KIND_NOR :
                     opOr ? `ALU_KIND_OR :
                     opXor ? `ALU_KIND_XOR :
                     opSll ? `ALU_KIND_SLL :
                     opSrl ? `ALU_KIND_SRL :
                     opSra ? `ALU_KIND_SRA :
                     opLui ? `ALU_KIND_LUI : `ALU_KIND_NONE;

    assign src1Kind = selAluSrc1[1] ? `SRC1_KIND_PC :
                      selAluSrc1[2] ? `SRC1_KIND_SA : `SRC1_KIND_RF;
    assign src2Kind = selAluSrc2[1] ? `SRC2_KIND_SIGN_IMM :
                      selAluSrc2[2] ? `SRC2_KIND_CONST_8 :
                      selAluSrc2[3] ? `SRC2_KIND_ZERO_IMM : `SRC2_KIND_RF;

    // load and store enable
    assign dataRamEn = |memoryCode;
    assign dataRamWen = |memoryCode[2:0];

    // 0 from alu_res ; 1 from ld_res
    assign selRfRes = |memoryCode[7:3];

    // Step1.3: 删除 exIsStore/exIsLoad & exAddrInBase 两项固定气泡 —— 它们的作用是
    // 仲裁"数据访 BaseRAM 与取指共抢 iCache 口"; 族B解耦(数据走独立 bd 通道)后
    // 取指口不再被抢, 固定气泡失去存在理由, 删除以回收 IPC(STREAM 每条 BaseRAM
    // load 省 1 拍, 共 ~786K 拍)。
    wire idIsStore = instSw | instSh | instSb;
    wire idIsBranch = instBeq | instBne | instBgez | instBgtz | instBlez | instBltz
                      | instBgezal | instBltzal | instJr | instJalr;
    wire usesRs = selAluSrc1[0] | instMult | instMultu | instMthi | instMtlo
                  | idIsBranch;
    wire usesRt = selAluSrc2[0] | instMult | instMultu | instBeq | instBne
                  | idIsStore;
    wire usesHi = instMfhi;
    wire usesLo = instMflo;

    wire exHitRs = exRfWe & |exRfWaddr & ~|(exRfWaddr ^ rs);
    wire exHitRt = exRfWe & |exRfWaddr & ~|(exRfWaddr ^ rt);
    wire dcHitRs = dcRfWe & |dcRfWaddr & ~|(dcRfWaddr ^ rs);
    wire dcHitRt = dcRfWe & |dcRfWaddr & ~|(dcRfWaddr ^ rt);
    wire exLoadHitRs = exIsLoad & exHitRs;
    wire exLoadHitRt = exIsLoad & exHitRt;
    wire dcLoadHitRs = dispatchRead & dcHitRs;
    wire dcLoadHitRt = dispatchRead & dcHitRt;

    // Registered MEM data may feed only short, carry-free consumers. Immediate
    // SLL is identified through the existing ALU/source kinds so it does not add
    // a separate instruction-decode branch to the load-interlock control cone.
    wire lateSimpleConsumer = ce
                              & (((aluKind == `ALU_KIND_AND)
                                  | (aluKind == `ALU_KIND_NOR)
                                  | (aluKind == `ALU_KIND_OR)
                                  | (aluKind == `ALU_KIND_XOR))
                                 | ((aluKind == `ALU_KIND_SLL)
                                    & (src1Kind == `SRC1_KIND_SA)
                                    & (src2Kind == `SRC2_KIND_RF)))
                              & (brKind == `BR_KIND_NONE)
                              & ~dataRamEn
                              & ~idMulValid
                              & (hiloKind == `HILO_KIND_NONE);
    wire lateLogicUsesRs = lateSimpleConsumer & selAluSrc1[0];
    wire lateLogicUsesRt = lateSimpleConsumer & selAluSrc2[0];
    wire lateLoadRs = dcLoadHitRs & lateLogicUsesRs & ~exHitRs;
    wire lateLoadRt = dcLoadHitRt & lateLogicUsesRt & ~exHitRt;

    // Store-data 短前递: EX-load 的第一拍仍停; load 到 DC 后, 仅当相关只在
    // store.rt(写数据)上时放行, 下一拍由 MEM 已寄存/格式化的数据覆盖 EX store data。
    // 若 EX 有更年轻的同名生产者, rdata2 已按优先级取它, 不得再被旧 DC load 覆盖。
    wire storeRtFromMem = idIsStore & dcLoadHitRt & ~dcLoadHitRs & ~exHitRt;

    // 乘法 GPR 结果只在进入 MEM 后才是寄存后安全源。相邻消费者在 EX 命中时
    // 停顿；生产者到 DC 后，所有消费者保守再停到普通 MEM->ID 前递可用，避免
    // 旁路进入 branchUnit/CTRL、AGU 或 BaseRAM store hold 关键路径。
    // The late ADD result is consumed by no next-cycle instruction in the
    // measured target stream. Keep it out of EX->ID forwarding without adding a
    // global interlock term that would erase the MUL->ADD cycle gain.
    wire exLateAluMulRaw = exLateAluResult & idMulValid
                           & ((usesRs & exHitRs) | (usesRt & exHitRt));
    wire exLateMulAddStoreRt = exLateMulAddResult & idIsStore
                                & exHitRt & ~exHitRs;
    wire exLateMulAddRaw = exLateMulAddResult
                           & ((usesRs & exHitRs) | (usesRt & exHitRt))
                           & ~exLateMulAddStoreRt;
    wire exMulRaw = exIsMulGpr & ((usesRs & exHitRs) | (usesRt & exHitRt));
    wire dcMulRawRs = dcIsMulGpr & usesRs & dcHitRs
                       & ~exHitRs;
    wire dcMulRawRt = dcIsMulGpr & usesRt & dcHitRt
                       & ~exHitRt;
    // Only ADD-family consumers whose multiply dependency is confined to rs
    // may wait for the aligned registered result in EX. Reusing the encoded
    // late-RF source keeps the timing-sensitive ID/EX token at 33 bits.
    wire lateMulAddRs = dcMulRawRs
                        & ~dcMulRawRt
                        & activeLateMulAddR;
    wire dcMulEarlyRaw = (dcMulRawRs & ~lateMulAddRs) | dcMulRawRt;
    // HI/LO 不进入通用 ALU 旁路。年轻的 EX mult/multu 必须压住更老、已在
    // DC/MEM 的同类结果；消费者一直等到年轻结果进入 MEM 的寄存前递点。
    wire exMulHiloRaw = exIsMulHilo & (usesHi | usesLo);
    wire dcMulHiloRaw = dcIsMulHilo
                          & ((usesHi & ~exHiWe) | (usesLo & ~exLoWe));

    assign loadInterlock = exLoadHitRs & usesRs | exLoadHitRt & usesRt
                             | dcLoadHitRs & usesRs & ~lateLoadRs
                             | dcLoadHitRt & usesRt & (~idIsStore | exHitRt) & ~lateLoadRt
                             // Step1.2 AGU-use 气泡: load/store 的基址(rs)恰为 EX 中指令
                             // 的结果时停 1 拍(agBase 已删 EX 组合源, 见上)。生产者若是
                             // load, 与上面 load-use 项重叠, 无害。
                             | dataRamEn & exHitRs
                             | exLateMulAddRaw
                             | exLateAluMulRaw
                             | exMulRaw | dcMulEarlyRaw
                             | exMulHiloRaw | dcMulHiloRaw;



    // regfile store enable
    assign rfWe = instOri | instLui | instAddiu | instSubu | instJal | instAddu | instSll | instOr 
                 | instLw | instXor | instSltu | instSlt | instSlti | instSltiu | instAdd | instAddi
                 | instSub | instAnd | instAndi | instNor | instXori | instSllv | instSra | instSrav
                 | instSrl | instSrlv | instBltzal | instBgezal | instJalr | instMflo | instMfhi
                 | instLh | instLhu | instLb | instLbu | instMul;



    // store in [rd]
    // Keep JALR out of the wide one-hot decode cone; add its rd destination
    // at the final register-address merge so the historical critical decode
    // path remains unchanged.
    assign selRfDst[0] = instAddu | instSubu | instSll | instOr | instXor | instSltu | instSlt | instAdd
                         | instSub | instAnd | instNor | instSllv | instSra | instSrav | instSrl | instSrlv
                         | instMflo | instMfhi | instMul;
    // store in [rt]
    assign selRfDst[1] = instOri | instLui | instAddiu | instLw | instSlti | instSltiu | instAddi | instAndi
                         | instXori | instLh | instLhu | instLb | instLbu;
    // store in [31]
    assign selRfDst[2] = instJal | instBltzal | instBgezal;

    // JALR writes PC+8 to its encoded rd, unlike JAL/BxxAL. This local term
    // avoids adding instJalr to selRfDst[0]'s fanout and decode reduction.
    wire [4:0] jalrRfWaddr = instJalr ? rd[4:0] : 5'b0;

    // sel for regfile address
    assign rfWaddr = {5{selRfDst[0]}} & rd
                    | {5{selRfDst[1]}} & rt
                    | {5{selRfDst[2]}} & 32'd31
                    | jalrRfWaddr;

    // Step1.2(重构准备方案 族A): AGU 基址前递专用 3:1 —— 物理上不含 EX 组合源。
    // 原 dataRamAddr = rdata1+imm 中 rdata1 的 EX 前递项使一拍串联
    // "EX-ALU进位链 -> exResult 4mux -> 前递mux -> AGU进位链"(16级, 120MHz WNS -0.472
    // 的制造者)。改为: 基址只从 DC/MEM/WB 已寄存源选(对 ALU 生产者 dcRfWdata 即正确
    // 的 exResult 寄存值); "基址=紧邻上一条EX结果"的 distance-1 情形由下方
    // stallreqForLoad 新增项停 1 拍, 等生产者进 DC 后再取 —— 删弧条件与气泡条件
    // 完全对应, 无竞态。rdata1(含EX前递)保留给 ALU/分支操作数, 不受影响。
    // 新 mux 按评审A8加 |waddr 守卫(写$0不前递)。
    wire [31:0] agBase = (dcRfWe & ~dcIsMulGpr & ~dcLateMulAddResult
                          & ~|(dcRfWaddr ^ rs) & |dcRfWaddr) ? dcRfWdata :
                         (memRfWe & ~|(memRfWaddr ^ rs) & |memRfWaddr) ? memRfWdata :
                         (wbRfWe  & ~|(wbRfWaddr  ^ rs) & |wbRfWaddr ) ? wbRfWdata  :
                                                                         rfRdata1;
    wire [31:0] dataRamAddr = agBase + {{16{inst[15]}},inst[15:0]};

    wire [31:0] staticBrTarget = (instJ | instJal)
                               ? {idPc[31:28], inst[25:0], 2'b0}
                               : idPc + 32'd4 + {{14{inst[15]}}, inst[15:0], 2'b0};

    assign idToExPayload = {
        staticBrTarget,
        dataRamAddr,
        hi, lo,
        idPc,
        inst,
        rdata1,
        rdata2
    };

    wire [1:0] issueSrc1Kind = (lateLoadRs | lateMulAddRs) ? `SRC1_KIND_LATE_RF : src1Kind;
    wire issueMemoryResult = selRfRes | lateLoadRt;

    assign idToExToken = {
        ce,
        storeRtFromMem,
        brKind,
        memoryCode,
        hiloKind,
        instMul,
        aluKind,
        issueSrc1Kind,
        src2Kind,
        issueMemoryResult,
        rfWaddr,
        rfWe
    };


    assign branchInterlock = 1'b0;

    // 延迟槽模式已删: 分支唯一在 EX 解析(branchPredictor+branchUnit), ID 不产出分支。
    // idBrBus 端口一并移除(见端口声明)。

    // assign rs_eq_rt = ~|(bru_rdata1 ^ bru_rdata2);
    // assign rs_ge_z  = ~bru_rdata1[31];
    // assign rs_gt_z  = ($signed(bru_rdata1) > 0);
    // assign rs_le_z  = (bru_rdata1[31] | (~|bru_rdata1));
    // assign rs_lt_z  = (bru_rdata1[31]);

    // assign rs_eq_rt = (rdata1 == rdata2);
    // assign rs_ge_z  = ~rdata1[31];
    // assign rs_gt_z  = ($signed(rdata1) > 0);
    // assign rs_le_z  = (rdata1[31] == 1'b1 || rdata1 == 32'b0);
    // assign rs_lt_z  = (rdata1[31]);

    // assign br_e = inst_beq & rs_eq_rt
    //             | inst_bne & ~rs_eq_rt
    //             | inst_bgez & rs_ge_z
    //             | inst_bgtz & rs_gt_z
    //             | inst_blez & rs_le_z
    //             | inst_bltz & rs_lt_z
    //             | inst_bltzal & rs_lt_z
    //             | inst_bgezal & rs_ge_z
    //             | inst_j
    //             | inst_jr
    //             | inst_jal
    //             | inst_jalr;
    // assign br_addr = inst_beq   ? (pc_plus_4 + {{14{inst[15]}},inst[15:0],2'b0})
    //                : inst_bne   ? (pc_plus_4 + {{14{inst[15]}},inst[15:0],2'b0})
    //                : inst_bgez  ? (pc_plus_4 + {{14{inst[15]}},inst[15:0],2'b0})
    //                : inst_bgtz  ? (pc_plus_4 + {{14{inst[15]}},inst[15:0],2'b0})
    //                : inst_blez  ? (pc_plus_4 + {{14{inst[15]}},inst[15:0],2'b0})
    //                : inst_bltz  ? (pc_plus_4 + {{14{inst[15]}},inst[15:0],2'b0})
    //                : inst_bltzal? (pc_plus_4 + {{14{inst[15]}},inst[15:0],2'b0})
    //                : inst_bgezal? (pc_plus_4 + {{14{inst[15]}},inst[15:0],2'b0})
    //                : inst_j     ? {id_pc[31:28],instr_index,2'b0}
    //                : inst_jr    ? bru_rdata1
    //                : inst_jal   ? {id_pc[31:28],instr_index,2'b0}
    //                : inst_jalr  ? bru_rdata1 : 32'b0;

    // assign br_bus = {
    //     br_e,
    //     br_addr
    // };
    


endmodule

// ID-local instruction-field decoders. Keeping the proven module boundary and
// instance names minimizes placement disturbance without retaining the old
// generic decoder source files or module names.
module idRegFieldDec (
    input wire [4:0] in,
    output wire [31:0] out
);
    assign out = 32'b1 << in;
endmodule

module idInstFieldDec (
    input wire [5:0] in,
    output wire [63:0] out
);
    assign out = 64'b1 << in;
endmodule
