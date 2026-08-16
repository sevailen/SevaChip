`ifdef SIMULATION
(* black_box *) module BUFG(
    input wire I,
    output wire O
);
endmodule

(* black_box *) module LUT5 #(
    parameter [31:0] INIT = 32'h00000000
) (
    input wire I0,
    input wire I1,
    input wire I2,
    input wire I3,
    input wire I4,
    output wire O
);
endmodule

(* black_box *) module MMCME2_BASE #(
    parameter BANDWIDTH = "OPTIMIZED",
    parameter CLKIN1_PERIOD = 0.0,
    parameter DIVCLK_DIVIDE = 1,
    parameter CLKFBOUT_MULT_F = 5.0,
    parameter CLKOUT0_DIVIDE_F = 1.0,
    parameter CLKOUT0_DUTY_CYCLE = 0.5,
    parameter CLKOUT0_PHASE = 0.0,
    parameter STARTUP_WAIT = "FALSE"
) (
    input wire CLKIN1,
    input wire CLKFBIN,
    input wire RST,
    input wire PWRDWN,
    output wire CLKFBOUT,
    output wire CLKOUT0,
    output wire LOCKED
);
endmodule
`endif
