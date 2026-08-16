// ========================================================================
// 分支策略: 分支预测 (branchPredictor + BTB, 分支在 EX 解析)。
//   延迟槽模式已删除, BTB 为唯一分支处理方式, 不再需要 USE_BP 切换宏。
// ========================================================================

`define FETCHSLOTWIDTH 33
`define DECODESLOTWIDTH 33
`define MEMORYFRAMEWIDTH 151
`define COMMITFRAMEWIDTH 136
`define REDIRECTWIDTH 33
`define ACCESSPORTWIDTH 69
`define EXECUTEBYPASSWIDTH 109
`define DISPATCHBYPASSWIDTH 109
`define MEMORYBYPASSWIDTH 104
`define COMMITBYPASSWIDTH 104
`define HILOPAIRDWIDTH 66

`define HOLDMASKWIDTH 8
`define ADVANCE 1'b0
`define FREEZE 1'b1
`define ZEROVALUE 32'b0


//除法div
`define DIV_IDLE 2'b00
`define DIV_ZERO 2'b01
`define DIV_RUN 2'b10
`define DIV_DONE 2'b11
`define DIV_RDY 1'b1
`define DIV_NRDY 1'b0
`define DIV_GO 1'b1
`define DIV_NOGO 1'b0