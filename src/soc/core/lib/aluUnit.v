module aluUnit(
    input wire [11:0] aluControl,
    input wire [31:0] aluSrc1,
    input wire [31:0] aluSrc2,
    output wire [31:0] aluResult
);

    wire subtractMode = aluControl[10] | aluControl[9] | aluControl[8];
    wire [32:0] arithmeticResult = {1'b0, aluSrc1}
                                 + {1'b0, subtractMode ? ~aluSrc2 : aluSrc2}
                                 + subtractMode;
    wire signedLess = (aluSrc1[31] != aluSrc2[31])
                    ? aluSrc1[31] : arithmeticResult[31];

    reg [31:0] selectedResult;

    always @* begin
        case (aluControl)
            12'b100000000000,
            12'b010000000000: selectedResult = arithmeticResult[31:0];
            12'b001000000000: selectedResult = {31'b0, signedLess};
            12'b000100000000: selectedResult = {31'b0, ~arithmeticResult[32]};
            12'b000010000000: selectedResult = aluSrc1 & aluSrc2;
            12'b000001000000: selectedResult = ~(aluSrc1 | aluSrc2);
            12'b000000100000: selectedResult = aluSrc1 | aluSrc2;
            12'b000000010000: selectedResult = aluSrc1 ^ aluSrc2;
            12'b000000001000: selectedResult = aluSrc2 << aluSrc1[4:0];
            12'b000000000100: selectedResult = aluSrc2 >> aluSrc1[4:0];
            12'b000000000010: selectedResult = $signed(aluSrc2) >>> aluSrc1[4:0];
            12'b000000000001: selectedResult = {aluSrc2[15:0], 16'b0};
            default: selectedResult = 32'b0;
        endcase
    end

    assign aluResult = selectedResult;

endmodule
