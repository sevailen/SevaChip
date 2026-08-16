`include "lib/core_defs.vh"
`include "lib/control_token.vh"
module pipeline(
    input wire clk,
    input wire rst,
    input wire [5:0] ext_int,
    input wire externalHold,

    output wire inst_sram_en,
    output wire [3:0] inst_sram_wen,
    output wire [31:0] inst_sram_addr,
    output wire [31:0] inst_sram_wdata,
    input wire [31:0] inst_sram_rdata,

    output wire data_sram_en,
    output wire [3:0] data_sram_wen,
    output wire [31:0] data_sram_addr,
    output wire [31:0] data_sram_wdata,
    input wire [31:0] data_sram_rdata,
    input wire [31:0] ext_sram_rdata,
    input wire data_response_is_ext,

    output wire [31:0] debug_wb_pc,
    output wire [3:0] debug_wb_rf_wen,
    output wire [4:0] debug_wb_rf_wnum,
    output wire [31:0] debug_wb_rf_wdata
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
    wire boothCaptureAdvanceA;
    wire boothCaptureAdvanceB;
    wire loadInterlock;
    wire branchInterlock;
    wire executeInterlock;
    wire idMulValid;
    wire idMulSigned;
    wire [31:0] idMulOperand1;
    wire [31:0] idMulOperand2;

    wire [`REDIRECTWIDTH-1:0] bpBus;
    wire [`REDIRECTWIDTH-1:0] bpToExBus;
    wire [`REDIRECTWIDTH-1:0] exBrBus;   // EX 产出的分支纠正 (分支预测模式, 唯一)
    wire exBrIndirect;                   // jr/jalr 标志 (EX->预测器, 排除出 BTB)
    wire exBrValid;
    wire exBrTaken;
    IF u_IF(
    	.clk             (clk             ),
        .rst             (rst             ),
        .stall           (stall           ),
        .brBus          (brBus          ),
        .bpBus          (bpBus          ),
        .ifToIcBus    (ifToIcBus    ),
        .inst_sram_en    (inst_sram_en    ),
        .inst_sram_wen   (inst_sram_wen   ),
        .inst_sram_addr  (inst_sram_addr  ),
        .inst_sram_wdata (inst_sram_wdata )
    );

    IC u_IC(
    	.clk          (clk          ),
        .rst          (rst          ),
        .stall        (stall        ),
        .ifToIcBus (ifToIcBus ),
        .brBus       (brBus       ),
        .icToIdBus (icToIdBus )
    );

    // 分支预测模式(唯一模式, 延迟槽已删): brBus 由 EX 驱动; 实例化 branchPredictor
    assign brBus = exBrBus;
    branchPredictor u_branchPredictor(
    	.clk          (clk          ),
        .rst          (rst          ),
        .stall        (stall        ),
        .ifPc        (ifToIcBus[31:0]),
        .icValid     (icToIdBus[`DECODESLOTWIDTH-1]),  // IC 槽 ce (bit 32)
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
        .idMulOperand1    (idMulOperand1   ),
        .idMulOperand2    (idMulOperand2   ),
        .icToIdBus       (icToIdBus      ),
        .inst_sram_rdata    (inst_sram_rdata   ),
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
        .boothCaptureAdvanceA(boothCaptureAdvanceA),
        .boothCaptureAdvanceB(boothCaptureAdvanceB),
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
        .idMulOperand1(idMulOperand1),
        .idMulOperand2(idMulOperand2),
        .memToRfBus   (memToRfBus   ),
        .dcToRfBus    (dcToRfBus    ),
        .exToDcPayload    (exToDcPayload),
        .exToDcToken      (exToDcToken),
        .mulResultToDc(mulResultToDc),
        .exToRfBus    (exToRfBus    ),
        .data_sram_en    (data_sram_en    ),
        .data_sram_wen   (data_sram_wen   ),
        .data_sram_addr  (data_sram_addr  ),
        .data_sram_wdata (data_sram_wdata )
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
        .data_sram_rdata (data_sram_rdata ),
        .ext_sram_rdata  (ext_sram_rdata  ),
        .data_response_is_ext (data_response_is_ext),
        .memToWbBus   (memToWbBus   ),
        .memToRfBus   (memToRfBus   )
    );
    
    WB u_WB(
    	.clk               (clk               ),
        .rst               (rst               ),
        .stall             (stall             ),
        .memToWbBus     (memToWbBus     ),
        .wbToRfBus      (wbToRfBus      ),
        .debug_wb_pc       (debug_wb_pc       ),
        .debug_wb_rf_wen   (debug_wb_rf_wen   ),
        .debug_wb_rf_wnum  (debug_wb_rf_wnum  ),
        .debug_wb_rf_wdata (debug_wb_rf_wdata )
    );

    STALL u_STALL(
    	.rst               (rst               ),
        .executeInterlock   (executeInterlock   ),
        .branchInterlock  (branchInterlock  ),
        .loadInterlock (loadInterlock ),
        .externalHold      (externalHold      ),
        .boothCaptureAdvanceA(boothCaptureAdvanceA),
        .boothCaptureAdvanceB(boothCaptureAdvanceB),
        .stall             (stall             )
    );
    
    
endmodule