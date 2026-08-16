`include "lib/core_defs.vh"
module STALL(
    input wire rst,
    input wire executeInterlock,
    input wire branchInterlock,
    input wire loadInterlock,
    input wire externalHold,

    // output reg flush,
    // output reg [31:0] new_pc,
    output wire boothCaptureAdvanceA,
    output wire boothCaptureAdvanceB,
    output reg [`HOLDMASKWIDTH-1:0] stall
);

    (* KEEP = "TRUE", DONT_TOUCH = "TRUE" *)
    wire boothCaptureAdvanceAReplica;
    (* KEEP = "TRUE", DONT_TOUCH = "TRUE" *)
    wire boothCaptureAdvanceBReplica;

    /* verilator lint_off MODMISSING */
    (* DONT_TOUCH = "TRUE" *)
    LUT5 #(
        .INIT(32'hFFFF0001)
    ) boothCaptureAdvanceALut (
        .I0(externalHold),
        .I1(executeInterlock),
        .I2(branchInterlock),
        .I3(loadInterlock),
        .I4(rst),
        .O(boothCaptureAdvanceAReplica)
    );

    (* DONT_TOUCH = "TRUE" *)
    LUT5 #(
        .INIT(32'hFFFF0001)
    ) boothCaptureAdvanceBLut (
        .I0(externalHold),
        .I1(executeInterlock),
        .I2(branchInterlock),
        .I3(loadInterlock),
        .I4(rst),
        .O(boothCaptureAdvanceBReplica)
    );

    /* verilator lint_on MODMISSING */

    assign boothCaptureAdvanceA = boothCaptureAdvanceAReplica;
    assign boothCaptureAdvanceB = boothCaptureAdvanceBReplica;

    always @ (*) begin
        if (rst) begin
            stall = `HOLDMASKWIDTH'b0;
        end
        else if (externalHold) begin
            stall = `HOLDMASKWIDTH'b00011111;
        end
        else if (executeInterlock) begin
            stall = `HOLDMASKWIDTH'b00011111;
        end
        else if (branchInterlock) begin
            stall = `HOLDMASKWIDTH'b00001111;
        end
        else if (loadInterlock) begin
            stall = `HOLDMASKWIDTH'b00001111;
        end
        else begin
            stall = `HOLDMASKWIDTH'b0;
        end
    end

endmodule