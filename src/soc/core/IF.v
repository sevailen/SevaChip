`include "lib/core_defs.vh"
module IF(
    input wire clk,
    input wire rst,
    input wire [`HOLDMASKWIDTH-1:0] stall,

    input wire [`REDIRECTWIDTH-1:0] brBus,
    input wire [`REDIRECTWIDTH-1:0] bpBus,

    output wire [`FETCHSLOTWIDTH-1:0] ifToIcBus,

    output wire inst_sram_en,
    output wire [3:0] inst_sram_wen,
    output wire [31:0] inst_sram_addr,
    output wire [31:0] inst_sram_wdata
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
    assign inst_sram_en = requestValid;
    assign inst_sram_wen = 4'b0;
    assign inst_sram_addr = pcReg;
    assign inst_sram_wdata = 32'b0;
endmodule
