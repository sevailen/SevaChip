`include "lib/core_defs.vh"
module core_top(
    input wire clk,
    input wire resetn,
    input wire [5:0] extInt,
    input wire externalHold,

    output wire instSramEn,
    output wire [3:0] instSramWen,
    output wire [31:0] instSramAddr,
    output wire [31:0] instSramWdata,
    input wire [31:0] instSramRdata,

    output wire dataSramEn,
    output wire [3:0] dataSramWen,
    output wire [31:0] dataSramAddr,
    output wire [31:0] dataSramWdata,
    input wire [31:0] dataSramRdata,
    input wire [31:0] extSramRdata,
    input wire dataResponseIsExt,

    output wire [31:0] debugWbPc,
    output wire [3:0] debugWbRfWen,
    output wire [4:0] debugWbRfWnum,
    output wire [31:0] debugWbRfWdata
);

    wire [31:0] instSramAddrV, dataSramAddrV;

    pipeline u_pipeline(
    	.clk               (clk               ),
        .rst               (~resetn           ),
        .extInt           (extInt           ),
        .externalHold      (externalHold      ),
        .instSramEn      (instSramEn      ),
        .instSramWen     (instSramWen     ),
        .instSramAddr    (instSramAddrV  ),
        .instSramWdata   (instSramWdata   ),
        .instSramRdata   (instSramRdata   ),
        .dataSramEn      (dataSramEn      ),
        .dataSramWen     (dataSramWen     ),
        .dataSramAddr    (dataSramAddrV  ),
        .dataSramWdata   (dataSramWdata   ),
        .dataSramRdata   (dataSramRdata   ),
        .extSramRdata    (extSramRdata    ),
        .dataResponseIsExt (dataResponseIsExt),
        .debugWbPc       (debugWbPc       ),
        .debugWbRfWen   (debugWbRfWen   ),
        .debugWbRfWnum  (debugWbRfWnum  ),
        .debugWbRfWdata (debugWbRfWdata )
    );

    addressMapperPair u_addressMapperPair (
        .instAddrV (instSramAddrV),
        .dataAddrV (dataSramAddrV),
        .instAddrP (instSramAddr),
        .dataAddrP (dataSramAddr)
    );
    
    
    
    
endmodule 