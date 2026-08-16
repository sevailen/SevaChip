`timescale 1ns/1ps

module uart_tx_engine #(
    parameter integer CLK_FREQ_HZ = 142000000,
    parameter integer BAUD        = 115200
) (
    input  wire       clk,
    input  wire       resetn,
    input  wire       launch,
    input  wire [7:0] launch_data,
    output wire       txd,
    output wire       busy
);
    reg [9:0] frame;
    reg [3:0] symbols_left;
    reg active;
    reg start_pending;
    reg launch_armed;
    wire baud_ce;

    assign txd = (active && !start_pending) ? frame[0] : 1'b1;
    assign busy = active;

    uart_baud_ce #(
        .CLK_FREQ_HZ(CLK_FREQ_HZ),
        .BAUD(BAUD),
        .OVERSAMPLE(1)
    ) baud_enable (
        .clk(clk),
        .resetn(resetn),
        .enable(active),
        .ce(baud_ce)
    );

    always @(posedge clk) begin
        if (!resetn) begin
            frame <= 10'b1111111111;
            symbols_left <= 4'd0;
            active <= 1'b0;
            start_pending <= 1'b0;
            launch_armed <= 1'b1;
        end else begin
            if (!launch)
                launch_armed <= 1'b1;
            else if (launch_armed)
                launch_armed <= 1'b0;

            if (!active) begin
                if (launch && launch_armed) begin
                    frame <= {1'b1, launch_data, 1'b0};
                    symbols_left <= 4'd10;
                    active <= 1'b1;
                    start_pending <= 1'b1;
                end
            end else if (start_pending) begin
                // uart_baud_ce initializes while active; begin the start bit
                // one clock later so every symbol still spans a full interval.
                start_pending <= 1'b0;
            end else if (baud_ce) begin
                if (symbols_left == 4'd1) begin
                    frame <= 10'b1111111111;
                    symbols_left <= 4'd0;
                    active <= 1'b0;
                end else begin
                    frame <= {1'b1, frame[9:1]};
                    symbols_left <= symbols_left - 1'b1;
                end
            end
        end
    end
endmodule
