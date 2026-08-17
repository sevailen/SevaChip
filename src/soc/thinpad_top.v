`default_nettype none

module thinpad_top #(
    parameter CPU_FREQ_HZ = 141000000
)(
    input wire clk_50M,           //50MHz 时钟输入
    input wire clk_11M0592,       //11.0592MHz 时钟输入（备用，可不用）

    input wire clock_btn,         //BTN5手动时钟按钮开关，带消抖电路，按下时为1
    input wire reset_btn,         //BTN6手动复位按钮开关，带消抖电路，按下时为1

    input  wire[3:0]  touch_btn,  //BTN1~BTN4，按钮开关，按下时为1
    input  wire[31:0] dip_sw,     //32位拨码开关，拨到“ON”时为1
    output wire[15:0] leds,       //16位LED，输出时1点亮
    output wire[7:0]  dpy0,       //数码管低位信号，包括小数点，输出1点亮
    output wire[7:0]  dpy1,       //数码管高位信号，包括小数点，输出1点亮

    //BaseRAM信号
    inout wire[31:0] base_ram_data,  //BaseRAM数据，低8位与CPLD串口控制器共享
    output wire[19:0] base_ram_addr, //BaseRAM地址
    output wire[3:0] base_ram_be_n,  //BaseRAM字节使能，低有效。如果不使用字节使能，请保持为0
    output wire base_ram_ce_n,       //BaseRAM片选，低有效
    output wire base_ram_oe_n,       //BaseRAM读使能，低有效
    output wire base_ram_we_n,       //BaseRAM写使能，低有效

    //ExtRAM信号
    inout wire[31:0] ext_ram_data,  //ExtRAM数据
    output wire[19:0] ext_ram_addr, //ExtRAM地址
    output wire[3:0] ext_ram_be_n,  //ExtRAM字节使能，低有效。如果不使用字节使能，请保持为0
    output wire ext_ram_ce_n,       //ExtRAM片选，低有效
    output wire ext_ram_oe_n,       //ExtRAM读使能，低有效
    output wire ext_ram_we_n,       //ExtRAM写使能，低有效

    //直连串口信号
    output wire txd,  //直连串口发送端
    input  wire rxd,  //直连串口接收端

    //Flash存储器信号，参考 JS28F640 芯片手册
    output wire [22:0]flash_a,      //Flash地址，a0仅在8bit模式有效，16bit模式无意义
    inout  wire [15:0]flash_d,      //Flash数据
    output wire flash_rp_n,         //Flash复位信号，低有效
    output wire flash_vpen,         //Flash写保护信号，低电平时不能擦除、烧写
    output wire flash_ce_n,         //Flash片选信号，低有效
    output wire flash_oe_n,         //Flash读使能信号，低有效
    output wire flash_we_n,         //Flash写使能信号，低有效
    output wire flash_byte_n,       //Flash 8bit模式选择，低有效。在使用flash的16位模式时请设为1

    //图像输出信号
    output wire[2:0] video_red,    //红色像素，3位
    output wire[2:0] video_green,  //绿色像素，3位
    output wire[1:0] video_blue,   //蓝色像素，2位
    output wire video_hsync,       //行同步（水平同步）信号
    output wire video_vsync,       //场同步（垂直同步）信号
    output wire video_clk,         //像素时钟输出
    output wire video_de           //行数据有效信号，用于区分消隐区

    // output wire [31:0] debug_wb_pc,
    // output wire [3:0] debug_wb_rf_wen,
    // output wire [4:0] debug_wb_rf_wnum,
    // output wire [31:0] debug_wb_rf_wdata
);

wire locked, ext_sample_locked, clk_10M, clk_20M, cpu_clk, soc_clk;
wire ramSampleClock;
pll_example clock_gen
 (

  .clk_in1(clk_50M),

  .clk_out1(cpu_clk),
  .clk_out2(soc_clk),

  .reset(reset_btn),
  .locked(locked)

 );

ext_sample_clock u_ext_sample_clock (
    .clk_in  (cpu_clk          ),
    .reset  (~locked         ),
    .clk_out (ramSampleClock  ),
    .locked (ext_sample_locked)
);

reg reset_of_clk10M;
wire clk, resetn;
assign clk = cpu_clk;
assign resetn = ~reset_of_clk10M;

always@(posedge clk or negedge ext_sample_locked) begin
    if(~ext_sample_locked) reset_of_clk10M <= 1'b1;
    else        reset_of_clk10M <= 1'b0;
end

reg [31:0] base_ram_data_r;
reg [19:0] base_ram_addr_r;
reg [3:0] base_ram_be_n_r;
reg base_ram_ce_n_r;
reg base_ram_oe_n_r;
reg base_ram_we_n_r;

reg [31:0] ext_ram_data_r;
reg [19:0] ext_ram_addr_r;
reg [3:0] ext_ram_be_n_r;
reg ext_ram_ce_n_r;
reg ext_ram_oe_n_r;
reg ext_ram_we_n_r;

wire stallreq_icache;
wire stallreq_iwb;
wire stallreq_data;

wire        cpu_inst_en;
wire [3 :0] cpu_inst_wen;
wire [31:0] cpu_inst_addr;
wire [31:0] cpu_inst_wdata;
wire [31:0] cpu_inst_rdata;

wire        cpu_data_en;
wire [3 :0] cpu_data_wen;
wire [31:0] cpu_data_addr;
wire [31:0] cpu_data_wdata;
wire [31:0] cpu_data_rdata;

wire [2:0]  data_target_en;
wire [3:0]  data_routed_wen;
wire [31:0] data_routed_addr;
wire [31:0] data_routed_wdata;

wire [31:0] base_data_rdata;
wire [31:0] ext_data_rdata;
wire data_response_is_ext;

wire [31:0] conf_rdata;

wire ird_req;
wire [31:0] ird_addr;
wire ireload;
wire [255:0] icacheline_new;

wire iwr_req;
wire [3:0] iwr_wstrb;
wire [31:0] iwr_addr;
wire [31:0] iwr_data;
wire iwr_end;

core_top u_mycpu_top(
    .clk               (clk               ),
    .resetn            (resetn            ),
    .ext_int           (6'b0              ),
    .externalHold      (stallreq_icache | stallreq_iwb | stallreq_data | stallreq_bdata),
    .inst_sram_en      (cpu_inst_en       ),
    .inst_sram_wen     (cpu_inst_wen      ),
    .inst_sram_addr    (cpu_inst_addr     ),
    .inst_sram_wdata   (cpu_inst_wdata    ),
    .inst_sram_rdata   (cpu_inst_rdata    ),
    .data_sram_en      (cpu_data_en       ),
    .data_sram_wen     (cpu_data_wen      ),
    .data_sram_addr    (cpu_data_addr     ),
    .data_sram_wdata   (cpu_data_wdata    ),
    .data_sram_rdata   (cpu_data_rdata    ),
    .ext_sram_rdata    (ext_data_rdata    ),
    .data_response_is_ext (data_response_is_ext)
);

data_access_router u_data_access_router(
    .clk          (clk              ),
    .resetn       (resetn           ),
    .request_en    (cpu_data_en        ),
    .request_wen   (cpu_data_wen       ),
    .request_addr  (cpu_data_addr      ),
    .request_wdata (cpu_data_wdata     ),
    .target_en     (data_target_en     ),
    .routed_wen    (data_routed_wen    ),
    .routed_addr   (data_routed_addr   ),
    .routed_wdata  (data_routed_wdata  ),
    .base_rdata    (base_data_rdata    ),
    .mmio_rdata    (conf_rdata        ),
    .response_rdata(cpu_data_rdata     ),
    .response_is_ext(data_response_is_ext)
);

wire [31:0] icache_rdata;
wire stallreq_bdata;
wire [31:0] bd_rdata;
assign cpu_inst_rdata = icache_rdata;
assign base_data_rdata = bd_rdata;
iCache u_icache(
    .clk            (clk),
    .resetn         (resetn),
    .stallreq       (stallreq_icache),
    .sram_en        (cpu_inst_en),
    .sram_wen       (4'b0),
    .sram_addr      (cpu_inst_addr),
    .sram_wdata     (32'b0),
    .sram_rdata     (icache_rdata),
    .inv_en         (1'b0),
    .inv_addr       (32'b0),
    .store_en       (data_target_en[0]),
    .store_wen      (data_routed_wen),
    .store_addr     (data_routed_addr),
    .store_wdata    (data_routed_wdata),
    .store_end      (iwr_end),
    .store_stallreq (stallreq_iwb),
    .wr_req         (iwr_req),
    .wr_wstrb       (iwr_wstrb),
    .wr_addr        (iwr_addr),
    .wr_data        (iwr_data),
    .rd_req         (ird_req),
    .rd_addr        (ird_addr),
    .reload         (ireload),
    .cacheline_new  (icacheline_new)
);

sram_ctrl u_ramAccessHub(
    .clk            (clk            ),
    .ramSampleClock (ramSampleClock ),
    .resetn         (resetn         ),

    .base_ram_data  (base_ram_data  ),
    .base_ram_addr  (base_ram_addr  ),
    .base_ram_be_n  (base_ram_be_n  ),
    .base_ram_ce_n  (base_ram_ce_n  ),
    .base_ram_oe_n  (base_ram_oe_n  ),
    .base_ram_we_n  (base_ram_we_n  ),
    .ext_ram_data   (ext_ram_data   ),
    .ext_ram_addr   (ext_ram_addr   ),
    .ext_ram_be_n   (ext_ram_be_n   ),
    .ext_ram_ce_n   (ext_ram_ce_n   ),
    .ext_ram_oe_n   (ext_ram_oe_n   ),
    .ext_ram_we_n   (ext_ram_we_n   ),

    .ird_req   (ird_req   ),
    .ird_addr  (ird_addr  ),
    .ireload    (ireload    ),
    .icacheline_new        (icacheline_new        ),
    .iwr_req  (iwr_req  ),
    .iwr_wstrb (iwr_wstrb ),
    .iwr_addr (iwr_addr ),
    .iwr_data (iwr_data ),
    .iwr_end  (iwr_end  ),

    .data_sram_en           (data_target_en[1]       ),
    .data_sram_wen          (data_routed_wen         ),
    .data_sram_addr         (data_routed_addr        ),
    .data_sram_wdata        (data_routed_wdata       ),
    .data_sram_rdata        (ext_data_rdata          ),
    .stallreq             (stallreq_data       ),

    .bd_en           (data_target_en[0]       ),
    .bd_wen          (data_routed_wen         ),
    .bd_addr         (data_routed_addr        ),
    .bd_rdata        (bd_rdata          ),
    .bd_stallreq     (stallreq_bdata      )
);

serialPortBank #(
    .CLK_FREQ_HZ (CPU_FREQ_HZ)
) u_serialPortBank(
    .clk        (clk        ),
    .resetn     (resetn     ),
    .conf_en    (data_target_en[2] ),
    .conf_wen   (data_routed_wen  ),
    .conf_addr  (data_routed_addr ),
    .conf_wdata (data_routed_wdata),
    .conf_rdata (conf_rdata      ),
    .txd        (txd        ),
    .rxd        (rxd        ),

    .switch     (8'b0     )
);

endmodule
