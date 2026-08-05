`include "lib/core_defs.vh"
module STALL(
    input wire rst,
    input wire executeInterlock,
    input wire branchInterlock,
    input wire loadInterlock,
    input wire externalHold,



    output reg [`HOLDMASKWIDTH-1:0] stall
);  
    always @ (*) begin
        stall = `HOLDMASKWIDTH'b0;
        if (loadInterlock)
            stall = `HOLDMASKWIDTH'b00001111;
        if (branchInterlock)
            stall = `HOLDMASKWIDTH'b00001111;
        if (executeInterlock)
            stall = `HOLDMASKWIDTH'b00011111;
        if (externalHold)
            stall = `HOLDMASKWIDTH'b00011111;
        if (rst)
            stall = `HOLDMASKWIDTH'b0;
    end

endmodule