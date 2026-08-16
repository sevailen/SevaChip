`include "lib/core_defs.vh"
module MEM(
    input wire clk,
    input wire rst,
    // input wire flush,
    input wire [`HOLDMASKWIDTH-1:0] stall,

    input wire [`MEMORYFRAMEWIDTH-1:0] dcToMemBus,
    input wire [31:0] data_sram_rdata,
    input wire [31:0] ext_sram_rdata,
    input wire data_response_is_ext,

    output wire [`COMMITFRAMEWIDTH-1:0] memToWbBus,
    
    output wire [`MEMORYBYPASSWIDTH-1:0] memToRfBus
);

    reg [`MEMORYFRAMEWIDTH-1:0] memoryFrameR;
    reg [31:0] baseReadLatch;
    reg [31:0] extensionReadLatch;
    reg extensionResponseR;

    // Step1.1: 冒泡/装载使能显式化+max_fanout (同 EX, 见重构准备方案 Step1.1)
    (* max_fanout = 32 *) wire memoryBubble = (stall[5]==`FREEZE && stall[6]==`ADVANCE);
    (* max_fanout = 32 *) wire memoryAdvance  = (stall[5]==`ADVANCE);

    always @ (posedge clk) begin
        if (rst) begin
            memoryFrameR <= `MEMORYFRAMEWIDTH'b0;
            baseReadLatch <= 32'b0;
            extensionReadLatch <= 32'b0;
            extensionResponseR <= 1'b0;
        end
        else if (memoryBubble) begin
            memoryFrameR <= `MEMORYFRAMEWIDTH'b0;
            baseReadLatch <= 32'b0;
            extensionReadLatch <= 32'b0;
            extensionResponseR <= 1'b0;
        end
        else if (memoryAdvance) begin
            memoryFrameR <= dcToMemBus;
            baseReadLatch <= data_sram_rdata;
            extensionReadLatch <= ext_sram_rdata;
            extensionResponseR <= data_response_is_ext;
        end
    end

    wire [31:0] memoryPc;
    wire dataRamEn;
    wire dataRamWen;
    wire [3:0] dataRamSel;
    wire selRfRes;
    wire rfWe;
    wire [4:0] rfWaddr;
    wire [31:0] rfWdata;
    wire [31:0] exResult;
    wire [31:0] formattedLoadData;
    wire [`HILOPAIRDWIDTH-1:0] hiloBus;
    wire [7:0] memoryCode;

    assign {
        memoryCode,         // 150:143
        hiloBus,       // 142:77
        memoryPc,         // 76:45
        dataRamEn,    // 44
        dataRamWen,   // 43
        dataRamSel,   // 42:39
        selRfRes,     // 38
        rfWe,          // 37
        rfWaddr,       // 36:32
        exResult       // 31:0
    } =  memoryFrameR;



    wire [31:0] selectedReadData = extensionResponseR ? extensionReadLatch : baseReadLatch;

    wire byteGrant3 = dataRamSel[3];
    wire byteGrant2 = dataRamSel[2] & ~dataRamSel[3];
    wire byteGrant1 = dataRamSel[1] & ~(|dataRamSel[3:2]);
    wire byteGrant0 = dataRamSel[0] & ~(|dataRamSel[3:1]);

    wire [7:0] byteData =
        ({8{byteGrant3}} & selectedReadData[31:24]) |
        ({8{byteGrant2}} & selectedReadData[23:16]) |
        ({8{byteGrant1}} & selectedReadData[15:8])  |
        ({8{byteGrant0}} & selectedReadData[7:0]);

    wire halfGrant2 = dataRamSel[2];
    wire halfGrant0 = dataRamSel[0] & ~dataRamSel[2];
    wire [15:0] halfData =
        ({16{halfGrant2}} & selectedReadData[31:16]) |
        ({16{halfGrant0}} & selectedReadData[15:0]);

    wire loadGrantLb  = memoryCode[7];
    wire loadGrantLbu = memoryCode[6] & ~memoryCode[7];
    wire loadGrantLh  = memoryCode[5] & ~(|memoryCode[7:6]);
    wire loadGrantLhu = memoryCode[4] & ~(|memoryCode[7:5]);
    wire loadGrantLw  = memoryCode[3] & ~(|memoryCode[7:4]);

    assign formattedLoadData =
        ({32{loadGrantLb}}  & {{24{byteData[7]}}, byteData}) |
        ({32{loadGrantLbu}} & {24'b0, byteData}) |
        ({32{loadGrantLh}}  & {{16{halfData[15]}}, halfData}) |
        ({32{loadGrantLhu}} & {16'b0, halfData}) |
        ({32{loadGrantLw}}  & selectedReadData);

    assign rfWdata = (selRfRes && dataRamEn) ? formattedLoadData : exResult;

    assign memToWbBus = {
        hiloBus,   // 135:70
        memoryPc,     // 69:38
        rfWe,      // 37
        rfWaddr,   // 36:32
        rfWdata    // 31:0
    };

    assign memToRfBus = {
        hiloBus,
        rfWe,
        rfWaddr,
        rfWdata
    };




endmodule