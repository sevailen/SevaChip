`timescale 1ns/1ps

module uart_controller #(
    parameter CLK_FREQ_HZ = 132000000,
    parameter BAUD = 9600
)(
    input wire clk,
    input wire resetn,
    input wire write_pulse,
    input wire [7:0] write_data,
    input wire read_pulse,
    output wire [7:0] read_data,
    output wire [1:0] status,
    output wire txd,
    input wire rxd
);
    reg [7:0] tx_command;
    reg tx_pending;
    reg [7:0] rx_buffer;
    reg rx_available;

    wire tx_busy;
    wire rx_done;
    wire [7:0] rx_data;
    wire tx_launch = tx_pending;

    assign status = {rx_available, ~tx_busy};
    assign read_data = rx_buffer;

    uart_tx_engine #(
        .CLK_FREQ_HZ(CLK_FREQ_HZ),
        .BAUD(BAUD)
    ) tx_engine (
        .clk(clk),
        .resetn(resetn),
        .launch(tx_launch),
        .launch_data(tx_command),
        .txd(txd),
        .busy(tx_busy)
    );

    uart_rx_engine #(
        .CLK_FREQ_HZ(CLK_FREQ_HZ),
        .BAUD(BAUD),
        .OVERSAMPLE(8)
    ) rx_engine (
        .clk(clk),
        .resetn(resetn),
        .rxd(rxd),
        .rx_done(rx_done),
        .rx_data(rx_data)
    );

    always @(posedge clk) begin
        if (!resetn) begin
            tx_pending <= 1'b0;
            tx_command <= 8'b0;
            rx_buffer <= 8'b0;
            rx_available <= 1'b0;
        end else begin
            tx_pending <= write_pulse;
            if (write_pulse)
                tx_command <= write_data;

            if (rx_done) begin
                rx_buffer <= rx_data;
                rx_available <= 1'b1;
            end else if (read_pulse && rx_available) begin
                rx_available <= 1'b0;
            end
        end
    end
endmodule
