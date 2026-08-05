module ext_sample_clock (
    input  wire clk_in,
    input  wire reset,
    output wire clk_out,
    output wire locked
);
    wire clkfb;
    wire clkfb_buf;
    wire clk_shifted;

`ifdef VERILATOR
    assign clk_out = clk_in;
    assign locked = ~reset;
`else
    MMCME2_BASE #(
        .BANDWIDTH("OPTIMIZED"),
        .CLKIN1_PERIOD(7.042),
        .DIVCLK_DIVIDE(1),
        .CLKFBOUT_MULT_F(7.000),
        .CLKOUT0_DIVIDE_F(7.000),
        .CLKOUT0_DUTY_CYCLE(0.500),
        .CLKOUT0_PHASE(270.000000),
        .STARTUP_WAIT("FALSE")
    ) u_mmcm (
        .CLKIN1(clk_in),
        .CLKFBIN(clkfb_buf),
        .RST(reset),
        .PWRDWN(1'b0),
        .CLKFBOUT(clkfb),
        .CLKOUT0(clk_shifted),
        .LOCKED(locked)
    );

    BUFG u_clkfb_buf (
        .I(clkfb),
        .O(clkfb_buf)
    );

    BUFG u_clkout_buf (
        .I(clk_shifted),
        .O(clk_out)
    );
`endif
endmodule
