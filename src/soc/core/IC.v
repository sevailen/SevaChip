`include "lib/core_defs.vh"
module IC (
    input wire clk,
    input wire rst,
    input wire [`HOLDMASKWIDTH-1:0] stall,

    input wire [`FETCHSLOTWIDTH-1:0] ifToIcBus,
    input wire [`REDIRECTWIDTH-1:0] brBus,

    output wire [`DECODESLOTWIDTH-1:0] icToIdBus
);

    wire capturePayload;
    wire invalidateSlot;

    icSlotControl u_icSlotControl(
        .stall          (stall),
        .redirectValid  (brBus[`REDIRECTWIDTH-1]),
        .capturePayload (capturePayload),
        .invalidateSlot (invalidateSlot)
    );

    icPayloadSlot #(
        .WIDTH (`FETCHSLOTWIDTH)
    ) u_icPayloadSlot(
        .clk             (clk),
        .rst             (rst),
        .capturePayload  (capturePayload),
        .invalidateSlot  (invalidateSlot),
        .incomingPayload (ifToIcBus),
        .visiblePayload  (icToIdBus)
    );

endmodule
