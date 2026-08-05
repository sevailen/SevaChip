module data_access_router (
    input  wire        clk,
    input  wire        resetn,

    input  wire        request_en,
    input  wire [3:0]  request_wen,
    input  wire [31:0] request_addr,
    input  wire [31:0] request_wdata,

    output wire [2:0]  target_en,
    output wire [3:0]  routed_wen,
    output wire [31:0] routed_addr,
    output wire [31:0] routed_wdata,

    input  wire [31:0] base_rdata,
    input  wire [31:0] mmio_rdata,
    output reg  [31:0] response_rdata,
    output wire        response_is_ext
);
    localparam [1:0] TARGET_BASE    = 2'b00;
    localparam [1:0] TARGET_EXT     = 2'b01;
    localparam [1:0] TARGET_MMIO    = 2'b10;
    localparam [1:0] TARGET_INVALID = 2'b11;

    wire memory_space = ~|request_addr[31:23];
    wire base_hit = memory_space && !request_addr[22];
    wire ext_hit  = memory_space && request_addr[22];
    wire mmio_hit = !memory_space;

    assign target_en = {
        request_en && mmio_hit,
        request_en && ext_hit,
        request_en && base_hit
    };
    assign routed_wen = request_wen;
    assign routed_addr = request_addr;
    assign routed_wdata = request_wdata;

    reg [1:0] response_target_q;
    assign response_is_ext = (response_target_q == TARGET_EXT);
    always @(posedge clk) begin
        if (!resetn)
            response_target_q <= TARGET_INVALID;
        else if (base_hit)
            response_target_q <= TARGET_BASE;
        else if (ext_hit)
            response_target_q <= TARGET_EXT;
        else
            response_target_q <= TARGET_MMIO;
    end

    always @* begin
        case (response_target_q)
            TARGET_BASE: response_rdata = base_rdata;
            TARGET_EXT:  response_rdata = 32'b0;
            TARGET_MMIO: response_rdata = mmio_rdata;
            default:     response_rdata = 32'b0;
        endcase
    end
endmodule
