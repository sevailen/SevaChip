`timescale 1ns/1ps

// Main-clock UART baud/oversample clock-enable generator.
// The output is a one-cycle pulse; no derived clock is generated.
module uart_baud_ce #(
    parameter integer CLK_FREQ_HZ = 142000000,
    parameter integer BAUD        = 115200,
    parameter integer OVERSAMPLE  = 1
) (
    input  wire clk,
    input  wire resetn,
    input  wire enable,
    output reg  ce
);
    // Widen operands before multiplication so parameter products cannot wrap
    // in Verilog's 32-bit integer arithmetic during elaboration.
    localparam [63:0] BAUD_WIDE = BAUD;
    localparam [63:0] OVERSAMPLE_WIDE = OVERSAMPLE;
    localparam [63:0] RATE_PRODUCT = BAUD_WIDE * OVERSAMPLE_WIDE;
    localparam integer RATE_HZ = ((BAUD > 0) && (OVERSAMPLE > 0) &&
                                  (RATE_PRODUCT <= 64'd2147483647))
                               ? RATE_PRODUCT : 1;
    localparam integer BASE_PERIOD = (CLK_FREQ_HZ >= RATE_HZ)
                                   ? (CLK_FREQ_HZ / RATE_HZ) : 1;
    localparam integer REMAINDER = (CLK_FREQ_HZ >= RATE_HZ)
                                 ? (CLK_FREQ_HZ % RATE_HZ) : 0;
    localparam integer COUNT_W = (BASE_PERIOD < 2)
                               ? 1 : $clog2(BASE_PERIOD + 1);
    localparam integer ERROR_W = (RATE_HZ < 2) ? 1 : $clog2(RATE_HZ);
    localparam [COUNT_W-1:0] BASE_COUNT = BASE_PERIOD;
    localparam [COUNT_W-1:0] BASE_COUNT_MINUS_ONE = BASE_PERIOD - 1;
    localparam [ERROR_W-1:0] REMAINDER_VALUE = REMAINDER;
    localparam [ERROR_W:0] RATE_LIMIT = RATE_HZ;

    reg [COUNT_W-1:0] countdown;
    reg [ERROR_W-1:0] error_acc;
    wire [ERROR_W:0] error_sum = {1'b0, error_acc} +
                                  {{1{1'b0}}, REMAINDER_VALUE};

    initial begin
        if (BAUD <= 0)
            $fatal(1, "uart_baud_ce: BAUD must be greater than zero");
        if (OVERSAMPLE <= 0)
            $fatal(1, "uart_baud_ce: OVERSAMPLE must be greater than zero");
        if (RATE_PRODUCT > 64'd2147483647)
            $fatal(1, "uart_baud_ce: BAUD*OVERSAMPLE exceeds supported integer range");
        if (CLK_FREQ_HZ < RATE_HZ)
            $fatal(1, "uart_baud_ce: CLK_FREQ_HZ must be at least BAUD*OVERSAMPLE");
    end

    always @(posedge clk) begin
        ce <= 1'b0;
        if (!resetn || !enable) begin
            countdown <= BASE_COUNT_MINUS_ONE;
            error_acc <= {ERROR_W{1'b0}};
        end else if (countdown != 0) begin
            countdown <= countdown - 1'b1;
        end else begin
            ce <= 1'b1;
            if (error_sum >= RATE_LIMIT) begin
                error_acc <= error_sum - RATE_LIMIT;
                countdown <= BASE_COUNT;
            end else begin
                error_acc <= error_sum;
                countdown <= BASE_COUNT_MINUS_ONE;
            end
        end
    end
endmodule
