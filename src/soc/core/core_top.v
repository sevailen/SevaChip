`include "lib/core_defs.vh"
module core_top(
    input wire clk,
    input wire resetn,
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

    wire [31:0] instSramAddrV, dataSramAddrV;

    pipeline u_pipeline(
    	.clk               (clk               ),
        .rst               (~resetn           ),
        .ext_int           (ext_int           ),
        .externalHold      (externalHold      ),
        .inst_sram_en      (inst_sram_en      ),
        .inst_sram_wen     (inst_sram_wen     ),
        .inst_sram_addr    (instSramAddrV  ),
        .inst_sram_wdata   (inst_sram_wdata   ),
        .inst_sram_rdata   (inst_sram_rdata   ),
        .data_sram_en      (data_sram_en      ),
        .data_sram_wen     (data_sram_wen     ),
        .data_sram_addr    (dataSramAddrV  ),
        .data_sram_wdata   (data_sram_wdata   ),
        .data_sram_rdata   (data_sram_rdata   ),
        .ext_sram_rdata    (ext_sram_rdata    ),
        .data_response_is_ext (data_response_is_ext),
        .debug_wb_pc       (debug_wb_pc       ),
        .debug_wb_rf_wen   (debug_wb_rf_wen   ),
        .debug_wb_rf_wnum  (debug_wb_rf_wnum  ),
        .debug_wb_rf_wdata (debug_wb_rf_wdata )
    );

    addressMapperPair u_addressMapperPair (
        .instAddrV (instSramAddrV),
        .dataAddrV (dataSramAddrV),
        .instAddrP (inst_sram_addr),
        .dataAddrP (data_sram_addr)
    );
    
    
    
    
endmodule 