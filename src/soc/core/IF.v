`include "lib/core_defs.vh"
module IF(
    input wire clk,
    input wire rst,
    input wire [`HOLDMASKWIDTH-1:0] stall,

    input wire [`REDIRECTWIDTH-1:0] brBus,
    input wire [`REDIRECTWIDTH-1:0] bpBus,

    output wire [`FETCHSLOTWIDTH-1:0] ifToIcBus,

    output wire instSramEn,
    output wire [3:0] instSramWen,
    output wire [31:0] instSramAddr,
    output wire [31:0] instSramWdata
);
    reg [31:0] pcReg;
    reg requestValid;
    wire redirectCommits = brBus[`REDIRECTWIDTH-1]
                         & (stall[4] == `ADVANCE);
    wire frontAdvances = (stall[0] == `ADVANCE);
    wire pcWrite = redirectCommits | frontAdvances;
    wire [31:0] flowPc = bpBus[`REDIRECTWIDTH-1]
                       ? bpBus[31:0]
                       : pcReg + 32'd4;
    wire [31:0] pcWriteData = redirectCommits
                            ? brBus[31:0]
                            : flowPc;

    always @(posedge clk) begin
        if (rst) begin
            pcReg <= 32'h7fff_fffc;
        end
        else if (pcWrite) begin
            pcReg <= pcWriteData;
        end
    end

    always @(posedge clk) begin
        if (rst) begin
            requestValid <= 1'b0;
        end
        else if (frontAdvances) begin
            requestValid <= 1'b1;
        end
    end

    assign ifToIcBus = {requestValid, pcReg};
    assign instSramEn = requestValid;
    assign instSramWen = 4'b0;
    assign instSramAddr = pcReg;
    assign instSramWdata = 32'b0;
endmodule
