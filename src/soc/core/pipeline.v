`include "lib/core_defs.vh"
`include "lib/control_token.vh"
module pipeline(
    input wire clk,
    input wire rst,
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
    wire [`FETCHSLOTWIDTH-1:0] ifToIcBus;
    wire [`DECODESLOTWIDTH-1:0] icToIdBus;
    wire [`ISSUEOPERANDWIDTH-1:0] idToExPayload;
    wire [`ISSUEPACKETWIDTH-1:0] idToExToken;
    wire [`DISPATCHFRAMEWIDTH-1:0] exToDcPayload;
    wire [`DISPATCHPACKETWIDTH-1:0] exToDcToken;
    wire [63:0] mulResultToDc;
    wire [`MEMORYFRAMEWIDTH-1:0] dcToMemBus;
    wire [`COMMITFRAMEWIDTH-1:0] memToWbBus;
    wire [`REDIRECTWIDTH-1:0] brBus; 
    wire [`ACCESSPORTWIDTH-1:0] exDtSramBus;
    wire [`EXECUTEBYPASSWIDTH-1:0] exToRfBus;
    wire [`DISPATCHBYPASSWIDTH-1:0] dcToRfBus;
    wire [`MEMORYBYPASSWIDTH-1:0] memToRfBus;
    wire [`COMMITBYPASSWIDTH-1:0] wbToRfBus;
    wire [`HOLDMASKWIDTH-1:0] stall;
    wire loadInterlock;
    wire branchInterlock;
    wire executeInterlock;
    wire idMulValid;
    wire idMulSigned;

    wire [`REDIRECTWIDTH-1:0] bpBus;
    wire [`REDIRECTWIDTH-1:0] bpToExBus;
    wire [`REDIRECTWIDTH-1:0] exBrBus;
    wire exBrIndirect;
    wire exBrValid;
    wire exBrTaken;
    IF u_IF(
    	.clk             (clk             ),
        .rst             (rst             ),
        .stall           (stall           ),
        .brBus          (brBus          ),
        .bpBus          (bpBus          ),
        .ifToIcBus    (ifToIcBus    ),
        .instSramEn    (instSramEn    ),
        .instSramWen   (instSramWen   ),
        .instSramAddr  (instSramAddr  ),
        .instSramWdata (instSramWdata )
    );

    IC u_IC(
    	.clk          (clk          ),
        .rst          (rst          ),
        .stall        (stall        ),
        .ifToIcBus (ifToIcBus ),
        .brBus       (brBus       ),
        .icToIdBus (icToIdBus )
    );

    assign brBus = exBrBus;
    branchPredictor u_branchPredictor(
    	.clk          (clk          ),
        .rst          (rst          ),
        .stall        (stall        ),
        .ifPc        (ifToIcBus[31:0]),
        .icValid     (icToIdBus[`DECODESLOTWIDTH-1]),
        .brBus       (brBus       ),
        .brValid    (exBrValid    ),
        .brTaken    (exBrTaken    ),
        .brIndirect (exBrIndirect ),
        .bpBus       (bpBus       ),
        .bpToExBus (bpToExBus )
    );


    ID u_ID(
    	.clk                (clk               ),
        .rst                (rst               ),
        .stall              (stall             ),
        .loadInterlock  (loadInterlock ),
        .branchInterlock   (branchInterlock  ),
        .idMulValid       (idMulValid      ),
        .idMulSigned      (idMulSigned     ),
        .icToIdBus       (icToIdBus      ),
        .instSramRdata    (instSramRdata   ),
        .exToRfBus       (exToRfBus      ),
        .dcToRfBus       (dcToRfBus      ),
        .memToRfBus      (memToRfBus     ),
        .wbToRfBus       (wbToRfBus      ),
        .idToExPayload    (idToExPayload),
        .idToExToken      (idToExToken),
        .brBus             (brBus            )
    );

    EX u_EX(
    	.clk             (clk             ),
        .rst             (rst             ),
        .stall           (stall           ),
        .executeInterlock (executeInterlock ),
        .brBus          (exBrBus        ),
        .exBrIndirect   (exBrIndirect   ),
        .exBrValid      (exBrValid      ),
        .exBrTaken      (exBrTaken      ),
        .bpToExBus    (bpToExBus    ),
        .idToExPayload (idToExPayload),
        .idToExToken   (idToExToken),
        .idMulValid   (idMulValid   ),
        .idMulSigned  (idMulSigned  ),
        .memToRfBus   (memToRfBus   ),
        .exToDcPayload    (exToDcPayload),
        .exToDcToken      (exToDcToken),
        .mulResultToDc(mulResultToDc),
        .exToRfBus    (exToRfBus    ),
        .dataSramEn    (dataSramEn    ),
        .dataSramWen   (dataSramWen   ),
        .dataSramAddr  (dataSramAddr  ),
        .dataSramWdata (dataSramWdata )
    );

    DC u_DC(
    	.clk           (clk           ),
        .rst           (rst           ),
        .stall         (stall         ),
        .exToDcPayload  (exToDcPayload),
        .exToDcToken    (exToDcToken),
        .mulResultFromEx(mulResultToDc),
        .dcToMemBus (dcToMemBus ),
        .dcToRfBus  (dcToRfBus  )
    );
    

    MEM u_MEM(
    	.clk             (clk             ),
        .rst             (rst             ),
        .stall           (stall           ),
        .dcToMemBus   (dcToMemBus   ),
        .dataSramRdata (dataSramRdata ),
        .extSramRdata  (extSramRdata  ),
        .dataResponseIsExt (dataResponseIsExt),
        .memToWbBus   (memToWbBus   ),
        .memToRfBus   (memToRfBus   )
    );
    
    WB u_WB(
    	.clk               (clk               ),
        .rst               (rst               ),
        .stall             (stall             ),
        .memToWbBus     (memToWbBus     ),
        .wbToRfBus      (wbToRfBus      ),
        .debugWbPc       (debugWbPc       ),
        .debugWbRfWen   (debugWbRfWen   ),
        .debugWbRfWnum  (debugWbRfWnum  ),
        .debugWbRfWdata (debugWbRfWdata )
    );

    STALL u_STALL(
    	.rst               (rst               ),
        .executeInterlock   (executeInterlock   ),
        .branchInterlock  (branchInterlock  ),
        .loadInterlock (loadInterlock ),
        .externalHold      (externalHold      ),
        .stall             (stall             )
    );
    
    
endmodule