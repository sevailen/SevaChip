`include "core_defs.vh"
module addressMapperPair (
    input wire [31:0] instAddrV,
    input wire [31:0] dataAddrV,
    output wire [31:0] instAddrP,
    output wire [31:0] dataAddrP
);

    function [31:0] mapVirtualAddress;
        input [31:0] virtualAddress;
        reg [2:0] virtualSegment;
        reg isKseg0;
        reg isKseg1;
        reg keepSegment;
        begin
            virtualSegment = virtualAddress[31:29];
            isKseg0 = virtualSegment == 3'b100;
            isKseg1 = virtualSegment == 3'b101;
            keepSegment = ~isKseg0 & ~isKseg1;
            mapVirtualAddress = {
                ({3{isKseg0}} & 3'b000)
              | ({3{isKseg1}} & 3'b000)
              | ({3{keepSegment}} & virtualSegment),
                virtualAddress[28:0]
            };
        end
    endfunction

    assign instAddrP = mapVirtualAddress(instAddrV);
    assign dataAddrP = mapVirtualAddress(dataAddrV);
endmodule
