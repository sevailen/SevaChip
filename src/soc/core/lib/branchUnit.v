module branchUnit(
    input wire [31:0] pc,
    input wire [31:0] inst,
    input wire [31:0] staticBrTarget,

    input wire [31:0] rdata1,
    input wire [31:0] rdata2,

    input wire [11:0] bruOp,

    // output wire br_e,
    // output wire [31:0] br_addr
    output wire [32:0] brBus,
    output wire realBrE,
    input wire [32:0] bpToExBus,
    output wire brIndirect   // 仅 jr: jr $ra 返回目标随调用点多变, 不宜进 BTB; jalr(间接调用)入 BTB
);

    wire brE;
    wire [31:0] brAddr;
    wire bpE;
    wire [31:0] bpAddr;
    wire [31:0] realBrAddr;

    wire rsEqRt = ~|(rdata1 ^ rdata2);
    wire rsZero = ~|rdata1;
    wire rsNegative = rdata1[31];

    wire equalClassTaken = (bruOp[11] & rsEqRt)
                         | (bruOp[10] & ~rsEqRt);
    wire negativeClassTaken = rsNegative & (|bruOp[7:5]);
    wire nonnegativeClassTaken = ~rsNegative
                               & (bruOp[9] | bruOp[4]
                                  | (bruOp[8] & ~rsZero)
                                  | (bruOp[7] & rsZero));
    wire unconditionalTaken = |bruOp[3:0];

    assign realBrE = equalClassTaken
                   | negativeClassTaken
                   | nonnegativeClassTaken
                   | unconditionalTaken;

    assign brIndirect = bruOp[2];   // 仅排除 jr; jalr 允许进 BTB

    // Direct targets arrive precomputed through the ID/EX register. Only
    // register jumps select the forwarded source operand in this stage.
    wire selectRegisterTarget = bruOp[2] | bruOp[0];
    assign realBrAddr = selectRegisterTarget ? rdata1 : staticBrTarget;

    assign {
        bpE,
        bpAddr
    } = bpToExBus;

    wire targetErr = |(realBrAddr ^ bpAddr);
    wire directionErr = bpE ^ realBrE;
    wire takenTargetErr = bpE & realBrE & targetErr;
    assign brE = directionErr | takenTargetErr;

    wire [31:0] pcPlus8 = pc + 32'h8;
    assign brAddr = brE
                  ? (realBrE ? realBrAddr : pcPlus8)
                  : 32'b0;

    assign brBus = {
        brE,
        brAddr
    };

endmodule