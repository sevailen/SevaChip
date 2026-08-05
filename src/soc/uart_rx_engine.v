`timescale 1ns/1ps




module uart_rx_engine #(
    parameter integer CLK_FREQ_HZ = 142000000,
    parameter integer BAUD        = 115200,
    parameter integer OVERSAMPLE  = 8
) (
    input  wire       clk,
    input  wire       resetn,
    input  wire       rxd,
    output reg        rx_done,
    output reg [7:0]  rx_data
);
    reg rx_meta = 1'b1;
    reg rx_sync = 1'b1;
    reg active = 1'b0;
    reg [2:0] sample_phase = 3'd0;
    reg [3:0] bit_index = 4'd0;
    reg [1:0] sample_ones = 2'd0;
    reg [7:0] shift_data = 8'd0;
    wire sample_ce;
    wire sample_vote = (sample_ones >= 2);

    uart_baud_ce #(
        .CLK_FREQ_HZ(CLK_FREQ_HZ),
        .BAUD(BAUD),
        .OVERSAMPLE(OVERSAMPLE)
    ) baud_enable (
        .clk(clk),
        .resetn(resetn),
        .enable(1'b1),
        .ce(sample_ce)
    );

    always @(posedge clk) begin
        rx_done <= 1'b0;
        if (!resetn) begin


            rx_meta <= 1'b1;
            rx_sync <= 1'b1;
            active <= 1'b0;
            sample_phase <= 3'd0;
            bit_index <= 4'd0;
            sample_ones <= 2'd0;
            shift_data <= 8'd0;
            rx_data <= 8'd0;
        end else begin
            rx_meta <= rxd;
            rx_sync <= rx_meta;
            if (!active) begin
                if (!rx_sync) begin



                    active <= 1'b1;
                    sample_phase <= 3'd0;
                    bit_index <= 4'd0;
                    sample_ones <= 2'd0;
                end
            end else if (sample_ce) begin



                if ((sample_phase == 3'd2) ||
                    (sample_phase == 3'd3) ||
                    (sample_phase == 3'd4))
                    sample_ones <= sample_ones + rx_sync;

                if (sample_phase == 3'd7) begin
                    sample_phase <= 3'd0;
                    sample_ones <= 2'd0;
                    if (bit_index == 4'd0) begin

                        if (sample_vote)
                            active <= 1'b0;
                        else
                            bit_index <= 4'd1;
                    end else if (bit_index <= 4'd8) begin

                        shift_data <= {sample_vote, shift_data[7:1]};
                        bit_index <= bit_index + 1'b1;
                    end else begin


                        active <= 1'b0;
                        if (sample_vote) begin
                            rx_data <= shift_data;
                            rx_done <= 1'b1;
                        end
                    end
                end else begin
                    sample_phase <= sample_phase + 1'b1;
                end
            end
        end
    end
endmodule
