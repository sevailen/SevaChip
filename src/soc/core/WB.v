`include "lib/core_defs.vh"
module WB(
    input wire clk,
    input wire rst,

    input wire [`HOLDMASKWIDTH-1:0] stall,

    input wire [`COMMITFRAMEWIDTH-1:0] memToWbBus,

    output wire [`COMMITBYPASSWIDTH-1:0] wbToRfBus,

    output wire [31:0] debugWbPc,
    output wire [3:0] debugWbRfWen,
    output wire [4:0] debugWbRfWnum,
    output wire [31:0] debugWbRfWdata
);

    localparam [31:0] COMMITPCMASK = 32'h5a3c_c3a5;

    reg [`HILOPAIRDWIDTH-1:0] commitHiloR;
    reg [37:0] commitWriteR;
    reg [31:0] commitPcCodeR;

    (* max_fanout = 32 *) wire commitBubble = (stall[6]==`FREEZE && stall[7]==`ADVANCE);
    (* max_fanout = 32 *) wire commitAdvance  = (stall[6]==`ADVANCE);

    always @ (posedge clk) begin
        if (rst || commitBubble) begin
            commitHiloR   <= {`HILOPAIRDWIDTH{1'b0}};
            commitWriteR    <= 38'b0;
            commitPcCodeR <= COMMITPCMASK;
        end
        else if (commitAdvance) begin
            commitHiloR   <= memToWbBus[135:70];
            commitWriteR    <= memToWbBus[37:0];
            commitPcCodeR <= memToWbBus[69:38] ^ COMMITPCMASK;
        end
    end

    assign wbToRfBus = {commitHiloR, commitWriteR};

    assign debugWbPc = commitPcCodeR ^ COMMITPCMASK;
    assign debugWbRfWen = {4{commitWriteR[37]}};
    assign debugWbRfWnum = commitWriteR[36:32];
    assign debugWbRfWdata = commitWriteR[31:0];

    
endmodule