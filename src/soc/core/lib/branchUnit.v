module branchUnit(
    input wire [31:0] pc,
    input wire [31:0] inst,
    input wire [31:0] staticBrTarget,

    input wire [31:0] rdata1,
    input wire [31:0] rdata2,

    input wire [11:0] bruOp,
    output wire [32:0] brBus,
    output wire realBrE,
    input wire [32:0] bpToExBus,
    output wire brIndirect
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

    // JR targets vary by caller and are excluded from the BTB; JALR remains eligible.
    assign brIndirect = bruOp[2];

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