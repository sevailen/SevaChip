`timescale 1ns/1ps

module serialPortBank #(
    parameter CLK_FREQ_HZ = 132000000
)(
    input wire clk,
    input wire resetn,
    input wire conf_en,
    input wire [3:0] conf_wen,
    input wire [31:0] conf_addr,
    input wire [31:0] conf_wdata,
    output wire [31:0] conf_rdata,
    output wire txd,
    input wire rxd,
    input wire [7:0] switch
);
    localparam [28:0] SERIAL_ADDRESS_PAGE = 29'h03FA007F;

    wire serialPageHit = (conf_addr[31:3] == SERIAL_ADDRESS_PAGE);
    wire wordAligned = (conf_addr[1:0] == 2'b00);
    wire dataRegisterHit = serialPageHit && wordAligned && !conf_addr[2];
    wire statusRegisterHit = serialPageHit && wordAligned && conf_addr[2];
    wire writeStrobe = conf_en && (|conf_wen);
    wire transmitRequest = writeStrobe && dataRegisterHit;
    wire receiveAcknowledge = conf_en && !writeStrobe && dataRegisterHit;

    wire [7:0] receivedByte;
    wire [1:0] serialFlags;
    wire serialTx;
    reg [31:0] serialReadLatch;

    wire [31:0] serialDataView = {24'd0, receivedByte};
    wire [31:0] serialStatusView = {30'd0, serialFlags};

    assign conf_rdata = serialReadLatch;
    assign txd = serialTx;

    uart_controller #(
        .CLK_FREQ_HZ(CLK_FREQ_HZ),
        .BAUD(9600)
    ) u_serialEngine (
        .clk(clk),
        .resetn(resetn),
        .write_pulse(transmitRequest),
        .write_data(conf_wdata[7:0]),
        .read_pulse(receiveAcknowledge),
        .read_data(receivedByte),
        .status(serialFlags),
        .txd(serialTx),
        .rxd(rxd)
    );

    always @(posedge clk) begin
        if (!resetn)
            serialReadLatch <= 32'd0;
        else if (conf_en) begin
            if (dataRegisterHit)
                serialReadLatch <= serialDataView;
            else if (statusRegisterHit)
                serialReadLatch <= serialStatusView;
            else
                serialReadLatch <= 32'd0;
        end
    end
endmodule
