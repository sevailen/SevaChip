`include "core_defs.vh"
module registerBank(
    input wire clk,
    input wire [4:0] raddr1,
    output wire [31:0] rdata1,
    input wire [4:0] raddr2,
    output wire [31:0] rdata2,
    
    input wire we,
    input wire [4:0] waddr,
    input wire [31:0] wdata
);
    reg [31:0] storageCells [31:0];
    // write
    always @ (posedge clk) begin
        if (we && waddr!=5'b0) begin
            storageCells[waddr] <= wdata;
        end
    end

    // read out 1
    assign rdata1 = (raddr1 == 5'b0) ? 32'b0 : storageCells[raddr1];

    // read out2
    assign rdata2 = (raddr2 == 5'b0) ? 32'b0 : storageCells[raddr2];
endmodule
