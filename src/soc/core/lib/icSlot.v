`include "core_defs.vh"

module icSlotControl (
    input  wire [`HOLDMASKWIDTH-1:0] stall,
    input  wire                redirectValid,
    output wire                capturePayload,
    output wire                invalidateSlot
);
    wire slotAdvances = (stall[1] == `ADVANCE);
    wire downstreamAdvances = (stall[2] == `ADVANCE);
    wire redirectCommits = redirectValid & (stall[4] == `ADVANCE);

    assign capturePayload = slotAdvances;
    assign invalidateSlot = redirectCommits
                          | (~slotAdvances & downstreamAdvances);
endmodule

module icPayloadSlot #(
    parameter WIDTH = `FETCHSLOTWIDTH
) (
    input  wire             clk,
    input  wire             rst,
    input  wire             capturePayload,
    input  wire             invalidateSlot,
    input  wire [WIDTH-1:0] incomingPayload,
    output wire [WIDTH-1:0] visiblePayload
);
    reg [WIDTH-1:0] payloadState;
    reg slotEmpty;

    always @(posedge clk) begin
        if (rst) begin
            payloadState <= {WIDTH{1'b0}};
        end
        else if (capturePayload) begin
            payloadState <= incomingPayload;
        end
    end

    always @(posedge clk) begin
        if (rst) begin
            slotEmpty <= 1'b1;
        end
        else if (invalidateSlot) begin
            slotEmpty <= 1'b1;
        end
        else if (capturePayload) begin
            slotEmpty <= 1'b0;
        end
    end

    assign visiblePayload = payloadState & {WIDTH{~slotEmpty}};
endmodule
