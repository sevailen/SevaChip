`include "lib/core_defs.vh"
`include "lib/control_token.vh"
module DC (
    input wire clk,
    input wire rst,
    input wire [`HOLDMASKWIDTH-1:0] stall,

    input wire [`DISPATCHFRAMEWIDTH-1:0] exToDcPayload,
    input wire [`DISPATCHPACKETWIDTH-1:0] exToDcToken,
    input wire [63:0] mulResultFromEx,

    output wire [`MEMORYFRAMEWIDTH-1:0] dcToMemBus,

    output wire [`DISPATCHBYPASSWIDTH-1:0] dcToRfBus
);

    reg [`DISPATCHFRAMEWIDTH-1:0] dispatchFrameR;
    reg [`DISPATCHPACKETWIDTH-1:0] dispatchPacketR;

    (* max_fanout = 32 *) wire dispatchBubble = (stall[4]==`FREEZE && stall[5]==`ADVANCE);
    (* max_fanout = 32 *) wire dispatchAdvance  = (stall[4]==`ADVANCE);

    always @ (posedge clk) begin
        if (rst) begin
            dispatchFrameR <= `DISPATCHFRAMEWIDTH'b0;
            dispatchPacketR <= `DISPATCHPACKETWIDTH'b0;
        end
        else if (dispatchBubble) begin
            dispatchPacketR[`DISPATCHPACKETVALIDBIT] <= 1'b0;
        end
        else if (dispatchAdvance) begin
            dispatchFrameR <= exToDcPayload;
            dispatchPacketR <= exToDcToken;
        end
    end

    wire dispatchValid = dispatchPacketR[`DISPATCHPACKETVALIDBIT];
    wire dispatchMultiply = dispatchPacketR[`DISPATCHPACKETMULBIT] & dispatchValid;
    wire dispatchBaseAccess = dispatchPacketR[`DISPATCHPACKETBASEBIT] & dispatchValid;
    wire [7:0] dispatchMemoryCode = dispatchValid ? dispatchPacketR[`DISPATCHPACKETMEMORYMSB:`DISPATCHPACKETMEMORYLSB] : 8'b0;
    wire [65:0] dispatchHiloPair = dispatchValid ? dispatchPacketR[`DISPATCHPACKETHILOMSB:`DISPATCHPACKETHILOLSB] : 66'b0;
    wire [3:0] dispatchByteMask = dispatchValid ? dispatchPacketR[`DISPATCHPACKETBYTEMSB:`DISPATCHPACKETBYTELSB] : 4'b0;
    wire dispatchMemoryResult = dispatchPacketR[`DISPATCHPACKETMEMORYRESULTBIT] & dispatchValid;
    wire dcRfWe = dispatchPacketR[`DISPATCHPACKETWRITEENABLEBIT] & dispatchValid;
    wire [4:0] dcRfWaddr = dispatchValid ? dispatchPacketR[`DISPATCHPACKETWRITEMSB:`DISPATCHPACKETWRITELSB] : 5'b0;
    wire dispatchRead = |dispatchMemoryCode[7:3];
    wire dispatchWrite = |dispatchMemoryCode[2:0];
    wire dispatchMemoryActive = dispatchRead | dispatchWrite;
    wire dispatchMemoryWrite = dispatchWrite;
    wire [31:0] dispatchPc = dispatchFrameR[`DISPATCHFRAMEPCMSB:`DISPATCHFRAMEPCLSB];
    wire [31:0] dispatchResult = dispatchFrameR[`DISPATCHFRAMERESULTMSB:`DISPATCHFRAMERESULTLSB];
    wire [63:0] mulResult = mulResultFromEx;

    wire dispatchMultiplyGpr = dispatchMultiply & dcRfWe;
    wire dispatchMultiplyHilo = dispatchMultiply & ~dcRfWe;
    wire [65:0] resolvedHiloPair = dispatchMultiplyHilo ? {1'b1, mulResult[63:32],
                                           1'b1, mulResult[31:0]} : dispatchHiloPair;
    wire [31:0] resolvedResult = dispatchMultiplyGpr ? mulResult[31:0] : dispatchResult;

    assign dcToMemBus = {
        dispatchMemoryCode,
        resolvedHiloPair,
        dispatchPc,
        dispatchMemoryActive,
        dispatchMemoryWrite,
        dispatchByteMask,
        dispatchMemoryResult,
        dcRfWe,
        dcRfWaddr,
        resolvedResult
    };

    assign dcToRfBus = {dispatchMultiplyHilo, dispatchMultiplyGpr,
                        dispatchBaseAccess, dispatchWrite, dispatchRead,
                        resolvedHiloPair, dcRfWe, dcRfWaddr, resolvedResult};
endmodule
