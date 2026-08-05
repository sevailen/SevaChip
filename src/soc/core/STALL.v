`include "lib/core_defs.vh"
module STALL(
    input wire rst,
    input wire executeInterlock,
    input wire branchInterlock,
    input wire loadInterlock,
    input wire externalHold,

    // output reg flush,
    // output reg [31:0] new_pc,
    output reg [`HOLDMASKWIDTH-1:0] stall
);  
    always @ (*) begin
        if (rst) begin
            stall = `HOLDMASKWIDTH'b0;
        end
        else if (externalHold) begin
            stall = `HOLDMASKWIDTH'b00011111;
        end
        else if (executeInterlock) begin
            stall = `HOLDMASKWIDTH'b00011111;
        end
        else if (branchInterlock) begin
            stall = `HOLDMASKWIDTH'b00001111;
        end
        else if (loadInterlock) begin
            stall = `HOLDMASKWIDTH'b00001111;
        end
        else begin
            stall = `HOLDMASKWIDTH'b0;
        end
    end

endmodule